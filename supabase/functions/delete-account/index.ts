import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }

  const authorization = request.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return Response.json({ error: "Sign in to delete your account." }, { status: 401 });
  }

  const projectURL = Deno.env.get("SUPABASE_URL");
  const publicKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!projectURL || !publicKey || !serviceRoleKey) {
    return Response.json({ error: "Account deletion is not configured." }, { status: 500 });
  }

  const userClient = createClient(projectURL, publicKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const adminClient = createClient(projectURL, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData.user) {
    return Response.json({ error: "Your sign-in has expired. Sign in again and retry." }, { status: 401 });
  }
  const userID = userData.user.id;

  const paths: string[] = [];
  for (let offset = 0; ; offset += 1000) {
    const { data: files, error } = await adminClient.storage
      .from("moments")
      .list(userID, { limit: 1000, offset });
    if (error) {
      return Response.json({ error: "Could not remove your saved photos. Please try again." }, { status: 500 });
    }
    paths.push(...(files ?? []).map((file) => `${userID}/${file.name}`));
    if (!files || files.length < 1000) break;
  }

  for (let start = 0; start < paths.length; start += 100) {
    const { error } = await adminClient.storage.from("moments").remove(paths.slice(start, start + 100));
    if (error) {
      return Response.json({ error: "Could not remove your saved photos. Please try again." }, { status: 500 });
    }
  }

  const { error: deletionError } = await adminClient.auth.admin.deleteUser(userID);
  if (deletionError) {
    return Response.json({ error: "Could not delete your account. Please try again." }, { status: 500 });
  }

  return new Response(null, { status: 204 });
});
