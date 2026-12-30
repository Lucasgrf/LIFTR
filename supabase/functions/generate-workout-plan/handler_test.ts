import { assertEquals } from "jsr:@std/assert@1";
import { DEMO_GLOBAL_RATE_LIMIT_MAX, resetDemoRateLimiter } from "./demo_utils.ts";
import { createHandler } from "./index.ts";

const BASE_ENV: Record<string, string> = {
  SUPABASE_URL: "https://example.supabase.co",
  SUPABASE_ANON_KEY: "anon-key-test",
  GEMINI_API_KEY: "secret-gemini-key",
};

function makeEnv(extra: Record<string, string> = {}): (k: string) => string | undefined {
  const merged = { ...BASE_ENV, ...extra };
  return (k) => merged[k];
}

const VALID_BODY = JSON.stringify({
  goal: "hypertrophy",
  experience: "intermediate",
  days_per_week: 4,
});

Deno.test("handler responds to OPTIONS with CORS allowlist when configured", async () => {
  const handler = createHandler({
    getEnv: makeEnv({ ALLOWED_ORIGINS: "https://liftr-demo.vercel.app" }),
  });

  const allowedResp = await handler(
    new Request("https://edge.local", {
      method: "OPTIONS",
      headers: { Origin: "https://liftr-demo.vercel.app" },
    }),
  );
  assertEquals(allowedResp.status, 204);
  assertEquals(
    allowedResp.headers.get("Access-Control-Allow-Origin"),
    "https://liftr-demo.vercel.app",
  );

  const deniedResp = await handler(
    new Request("https://edge.local", {
      method: "OPTIONS",
      headers: { Origin: "https://evil.example" },
    }),
  );
  assertEquals(deniedResp.headers.get("Access-Control-Allow-Origin"), null);
});

Deno.test("handler rejects non-POST with 405 and missing JWT with 401", async () => {
  const handler = createHandler({ getEnv: makeEnv() });

  const getResp = await handler(new Request("https://edge.local", { method: "GET" }));
  assertEquals(getResp.status, 405);

  const unauthResp = await handler(
    new Request("https://edge.local", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: VALID_BODY,
    }),
  );
  assertEquals(unauthResp.status, 401);
});

Deno.test("handler rejects oversized payloads (>16KB) with 413", async () => {
  const handler = createHandler({ getEnv: makeEnv() });
  const big = "x".repeat(20_000);
  const resp = await handler(
    new Request("https://edge.local", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-liftr-demo": "true",
      },
      body: big,
    }),
  );
  assertEquals(resp.status, 413);
});

Deno.test("handler never sends Gemini API key in URL query string and sanitizes 502 errors", async () => {
  resetDemoRateLimiter();
  const seenUrls: string[] = [];
  let sawHeaderKey = false;

  const mockFetch: typeof fetch = (input, init) => {
    const url = typeof input === "string"
      ? input
      : input instanceof URL
      ? input.toString()
      : input.url;
    seenUrls.push(url);
    const headers = new Headers(init?.headers);
    if (url.includes("generativelanguage.googleapis.com")) {
      if (headers.get("x-goog-api-key") === "secret-gemini-key") {
        sawHeaderKey = true;
      }
      if (url.includes("/models?pageSize=")) {
        return Promise.resolve(
          new Response(
            JSON.stringify({
              models: [{
                name: "models/gemini-2.5-flash",
                supportedGenerationMethods: ["generateContent"],
              }],
            }),
            { status: 200 },
          ),
        );
      }
      return Promise.resolve(
        new Response(
          JSON.stringify({
            error: { message: "internal-project-12345 backend crash" },
          }),
          { status: 500 },
        ),
      );
    }
    return Promise.resolve(new Response("[]", { status: 200 }));
  };

  const handler = createHandler({ fetchFn: mockFetch, getEnv: makeEnv() });
  const resp = await handler(
    new Request("https://edge.local", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-liftr-demo": "true",
        "cf-connecting-ip": "203.0.113.99",
      },
      body: VALID_BODY,
    }),
  );

  assertEquals(resp.status, 502);
  const body = await resp.json() as { error: string; message: string };
  assertEquals(body.error, "AI_GENERATION_FAILED");
  assertEquals(body.message.includes("internal-project-12345"), false);
  assertEquals(sawHeaderKey, true);
  for (const url of seenUrls) {
    assertEquals(url.includes("key="), false);
    assertEquals(url.includes("secret-gemini-key"), false);
  }
  resetDemoRateLimiter();
});

Deno.test("handler enforces demo global hourly circuit breaker", async () => {
  resetDemoRateLimiter();
  const mockFetch: typeof fetch = () =>
    Promise.resolve(new Response("[]", { status: 200 }));
  const handler = createHandler({
    fetchFn: mockFetch,
    getEnv: makeEnv({ GEMINI_API_KEY: "" }),
    nowMs: () => 1_700_000_000_000,
  });

  // Exhaust global bucket with distinct IPs (each IP only sends 1 request).
  for (let i = 0; i < DEMO_GLOBAL_RATE_LIMIT_MAX; i++) {
    const r = await handler(
      new Request("https://edge.local", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-liftr-demo": "true",
          "cf-connecting-ip": `198.51.100.${i}`,
        },
        body: VALID_BODY,
      }),
    );
    assertEquals(r.status, 503); // Reached GEMINI_KEY_NOT_CONFIGURED (allowed past rate limit)
  }

  const blocked = await handler(
    new Request("https://edge.local", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "x-liftr-demo": "true",
        "cf-connecting-ip": "203.0.113.200",
      },
      body: VALID_BODY,
    }),
  );
  assertEquals(blocked.status, 429);
  resetDemoRateLimiter();
});
