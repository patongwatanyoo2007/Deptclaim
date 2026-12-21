import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(
  body: Record<string, string>,
  status: number,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }

  let payload: unknown;
  try {
    payload = await request.json();
  } catch {
    return jsonResponse({ error: "Invalid request." }, 400);
  }

  if (
    typeof payload !== "object" ||
    payload === null ||
    !("username" in payload) ||
    !("password" in payload) ||
    typeof payload.username !== "string" ||
    typeof payload.password !== "string"
  ) {
    return jsonResponse({ error: "Invalid request." }, 400);
  }

  const username = payload.username.trim();
  const password = payload.password;
  const normalizedUsername = username.toLowerCase();
  const isEmailLogin = username.includes("@");

  if (
    username.length > 320 ||
    (!isEmailLogin &&
      !/^[a-z0-9][a-z0-9._-]{2,31}$/.test(normalizedUsername)) ||
    password.length === 0 ||
    password.length > 128
  ) {
    return jsonResponse({ error: "Invalid username or password." }, 400);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const apiKey = request.headers.get("apikey") ??
    Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !apiKey || !serviceRoleKey) {
    console.error("Username login is missing required Supabase environment.");
    return jsonResponse({ error: "Login service is unavailable." }, 503);
  }

  try {
    let email = username;
    if (!isEmailLogin) {
      const admin = createClient(supabaseUrl, serviceRoleKey, {
        auth: { autoRefreshToken: false, persistSession: false },
      });
      const { data, error } = await admin.rpc(
        "lookup_auth_email_for_username",
        { input_username: normalizedUsername },
      );
      if (error) {
        console.error("Username lookup failed:", error.message);
        return jsonResponse({ error: "Login service is unavailable." }, 503);
      }
      email = typeof data === "string"
        ? data
        : `${normalizedUsername}@invalid.deptclaim.local`;
    }

    const authResponse = await fetch(
      `${supabaseUrl}/auth/v1/token?grant_type=password`,
      {
        method: "POST",
        headers: {
          apikey: apiKey,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ email, password }),
      },
    );

    if (authResponse.status === 429) {
      return jsonResponse(
        { error: "Too many login attempts. Please try again later." },
        429,
      );
    }
    if (!authResponse.ok) {
      let authError: unknown;
      try {
        authError = JSON.parse(await authResponse.text());
      } catch {
        authError = null;
      }
      if (
        typeof authError === "object" &&
        authError !== null &&
        (("error_code" in authError &&
          authError.error_code === "email_not_confirmed") ||
          ("code" in authError && authError.code === "email_not_confirmed") ||
          ("msg" in authError &&
            typeof authError.msg === "string" &&
            authError.msg.toLowerCase().includes("email not confirmed")))
      ) {
        return jsonResponse(
          { error: "Please confirm your registration email before signing in." },
          403,
        );
      }
      return jsonResponse(
        { error: "Invalid username or password." },
        401,
      );
    }

    return new Response(await authResponse.text(), {
      status: authResponse.status,
      headers: {
        ...corsHeaders,
        "Content-Type":
          authResponse.headers.get("Content-Type") ?? "application/json",
      },
    });
  } catch (error) {
    console.error(
      "Username login request failed:",
      error instanceof Error ? error.message : "Unknown error",
    );
    return jsonResponse({ error: "Login service is unavailable." }, 503);
  }
});
