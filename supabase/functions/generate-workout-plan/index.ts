import { z } from "npm:zod@3.23.8";
import {
  buildFastThinkingConfig,
  checkDemoRateLimit,
  checkUserRateLimit,
  DEMO_FALLBACK_CATALOG,
  extractClientIp,
  shouldRetrySameModel,
} from "./demo_utils.ts";
import {
  buildGeminiPrompts,
  type CatalogExercise,
  CatalogExerciseSchema,
  extractJsonObject,
  type GeminiModelDescriptor,
  GenerateWorkoutRequestSchema,
  type GroundedPlan,
  rankGeminiCandidateModels,
  validateAndGroundPlan,
} from "./grounding.ts";

const GEMINI_BASE_URL = "https://generativelanguage.googleapis.com/v1beta";
const MAX_REQUEST_BYTES = 16_384;
const SUPABASE_FETCH_TIMEOUT_MS = 5_000;

const BASE_CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-liftr-demo",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

const GeminiApiResponseSchema = z.object({
  candidates: z.array(
    z.object({
      content: z.object({
        parts: z.array(
          z.object({
            text: z.string().optional(),
            thought: z.boolean().optional(),
          }),
        ),
      }),
    }),
  ).min(1),
});

const GeminiModelsListSchema = z.object({
  models: z.array(
    z.object({
      name: z.string(),
      supportedGenerationMethods: z.array(z.string()).optional(),
    }),
  ).optional(),
});

export type HandlerDeps = {
  fetchFn?: typeof fetch;
  getEnv?: (key: string) => string | undefined;
  nowMs?: () => number;
};

function resolveCorsHeaders(
  req: Request,
  getEnv: (key: string) => string | undefined,
): Record<string, string> {
  const allowlistRaw = getEnv("ALLOWED_ORIGINS")?.trim() ?? "";
  if (!allowlistRaw) {
    return { ...BASE_CORS_HEADERS, "Access-Control-Allow-Origin": "*" };
  }
  const allowed = allowlistRaw
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);
  const origin = req.headers.get("Origin")?.trim() ?? "";
  if (origin && allowed.includes(origin)) {
    return {
      ...BASE_CORS_HEADERS,
      "Access-Control-Allow-Origin": origin,
      Vary: "Origin",
    };
  }
  return { ...BASE_CORS_HEADERS, Vary: "Origin" };
}

function jsonResponse(
  body: unknown,
  status: number,
  corsHeaders: Record<string, string>,
  extraHeaders?: Record<string, string>,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: extraHeaders ? { ...corsHeaders, ...extraHeaders } : corsHeaders,
  });
}

function sanitizeApiKey(raw: string): string {
  return raw
    .trim()
    .replace(/^Bearer\s+/i, "")
    .replace(/^["']+|["']+$/g, "")
    .trim();
}

async function hashToken(token: string): Promise<string> {
  const encoded = new TextEncoder().encode(token);
  const digest = await crypto.subtle.digest("SHA-256", encoded);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

async function verifyAuthenticatedUser(
  fetchFn: typeof fetch,
  supabaseUrl: string,
  anonKey: string,
  authHeader: string,
): Promise<boolean> {
  try {
    const resp = await fetchFn(`${supabaseUrl}/auth/v1/user`, {
      method: "GET",
      headers: {
        Authorization: authHeader,
        apikey: anonKey,
      },
      signal: AbortSignal.timeout(SUPABASE_FETCH_TIMEOUT_MS),
    });
    return resp.ok;
  } catch {
    return false;
  }
}

async function fetchUserVisibleCatalog(
  fetchFn: typeof fetch,
  supabaseUrl: string,
  anonKey: string,
  authHeader: string,
): Promise<CatalogExercise[]> {
  const endpoint = `${supabaseUrl}/rest/v1/exercises` +
    "?select=id,name,primary_muscle_group,equipment,movement_pattern" +
    "&deleted_at=is.null&order=name.asc&limit=300";

  const resp = await fetchFn(endpoint, {
    method: "GET",
    headers: {
      Authorization: authHeader,
      apikey: anonKey,
      Accept: "application/json",
    },
    signal: AbortSignal.timeout(SUPABASE_FETCH_TIMEOUT_MS),
  });

  if (!resp.ok) {
    throw new Error(`Falha ao consultar catálogo (${resp.status}).`);
  }

  const rawList = await resp.json() as unknown;
  const parsed = z.array(CatalogExerciseSchema).safeParse(rawList);
  if (!parsed.success) {
    throw new Error("Catálogo de exercícios em formato inesperado.");
  }
  return parsed.data;
}

async function fetchPublicBaseCatalog(
  fetchFn: typeof fetch,
  supabaseUrl: string,
  anonKey: string,
): Promise<CatalogExercise[]> {
  try {
    const endpoint = `${supabaseUrl}/rest/v1/exercises` +
      "?select=id,name,primary_muscle_group,equipment,movement_pattern" +
      "&deleted_at=is.null&is_custom=eq.false&order=name.asc&limit=300";

    const resp = await fetchFn(endpoint, {
      method: "GET",
      headers: {
        Authorization: `Bearer ${anonKey}`,
        apikey: anonKey,
        Accept: "application/json",
      },
      signal: AbortSignal.timeout(SUPABASE_FETCH_TIMEOUT_MS),
    });
    if (!resp.ok) return [...DEMO_FALLBACK_CATALOG];

    const rawList = await resp.json() as unknown;
    const parsed = z.array(CatalogExerciseSchema).safeParse(rawList);
    if (!parsed.success || parsed.data.length === 0) {
      return [...DEMO_FALLBACK_CATALOG];
    }
    return parsed.data;
  } catch {
    return [...DEMO_FALLBACK_CATALOG];
  }
}

async function discoverModelsForKey(
  fetchFn: typeof fetch,
  apiKey: string,
): Promise<GeminiModelDescriptor[]> {
  try {
    const url = `${GEMINI_BASE_URL}/models?pageSize=100`;
    const resp = await fetchFn(url, {
      method: "GET",
      headers: { "x-goog-api-key": apiKey },
      signal: AbortSignal.timeout(4000),
    });
    if (!resp.ok) return [];
    const raw = await resp.json() as unknown;
    const parsed = GeminiModelsListSchema.safeParse(raw);
    return parsed.success ? (parsed.data.models ?? []) : [];
  } catch {
    return [];
  }
}

async function callGeminiModelOnce(params: {
  fetchFn: typeof fetch;
  apiKey: string;
  modelId: string;
  system: string;
  user: string;
  temperature: number;
  useJsonMimeType: boolean;
  disableThinking?: boolean;
  catalog: readonly CatalogExercise[];
}): Promise<GroundedPlan> {
  const cleanModel = params.modelId.replace(/^models\//i, "");
  const url = `${GEMINI_BASE_URL}/models/${cleanModel}:generateContent`;

  const generationConfig: Record<string, unknown> = {
    temperature: params.temperature,
  };
  if (params.useJsonMimeType) {
    generationConfig.responseMimeType = "application/json";
  }
  if (params.disableThinking) {
    const thinkingConfig = buildFastThinkingConfig(cleanModel);
    if (thinkingConfig) {
      generationConfig.thinkingConfig = thinkingConfig;
    }
  }

  const resp = await params.fetchFn(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-goog-api-key": params.apiKey,
    },
    body: JSON.stringify({
      systemInstruction: { parts: [{ text: params.system }] },
      contents: [{ role: "user", parts: [{ text: params.user }] }],
      generationConfig,
    }),
    signal: AbortSignal.timeout(20_000),
  });

  if (!resp.ok) {
    let detail = "";
    try {
      const errBody = await resp.json() as {
        error?: { message?: string; status?: string };
      };
      if (errBody?.error?.message) {
        detail = `: ${errBody.error.message}`;
      }
    } catch {
      // Ignore non-JSON error body
    }
    throw new Error(
      `Gemini (${cleanModel}) retornou HTTP ${resp.status}${detail}`,
    );
  }

  const rawBody = await resp.json() as unknown;
  const parsedEnvelope = GeminiApiResponseSchema.safeParse(rawBody);
  if (!parsedEnvelope.success) {
    throw new Error(`Resposta do modelo ${cleanModel} sem conteúdo utilizável.`);
  }

  const parts = parsedEnvelope.data.candidates[0].content.parts;
  const nonThoughtParts = parts.filter((p) => p.thought !== true);
  const effectiveParts = nonThoughtParts.length > 0 ? nonThoughtParts : parts;

  const rawText = effectiveParts.map((p) => p.text ?? "").join("\n");
  const decoded = extractJsonObject(rawText);
  return validateAndGroundPlan(decoded, params.catalog);
}

async function generateWithFallbackModels(params: {
  fetchFn: typeof fetch;
  apiKey: string;
  system: string;
  user: string;
  catalog: readonly CatalogExercise[];
}): Promise<{ plan: GroundedPlan; model: string }> {
  const discovered = await discoverModelsForKey(params.fetchFn, params.apiKey);
  const candidates = rankGeminiCandidateModels(discovered).slice(0, 10);
  const errors: string[] = [];
  const deadlineMs = Date.now() + 50_000;

  for (const modelId of candidates) {
    if (Date.now() >= deadlineMs) {
      break;
    }
    try {
      const plan = await callGeminiModelOnce({
        fetchFn: params.fetchFn,
        apiKey: params.apiKey,
        modelId,
        system: params.system,
        user: params.user,
        temperature: 0.2,
        useJsonMimeType: true,
        disableThinking: true,
        catalog: params.catalog,
      });
      return { plan, model: modelId };
    } catch (firstErr) {
      const firstMsg = firstErr instanceof Error
        ? firstErr.message
        : String(firstErr);
      console.error(
        `[generate-workout-plan] model=${modelId} attempt=1 failed: ${firstMsg}`,
      );

      if (shouldRetrySameModel(firstMsg) && Date.now() < deadlineMs) {
        try {
          const plan = await callGeminiModelOnce({
            fetchFn: params.fetchFn,
            apiKey: params.apiKey,
            modelId,
            system: params.system,
            user: params.user,
            temperature: 0.1,
            useJsonMimeType: !firstMsg.includes("HTTP 400"),
            disableThinking: false,
            catalog: params.catalog,
          });
          return { plan, model: modelId };
        } catch (retryErr) {
          const retryMsg = retryErr instanceof Error
            ? retryErr.message
            : String(retryErr);
          console.error(
            `[generate-workout-plan] model=${modelId} attempt=2 failed: ${retryMsg}`,
          );
          errors.push(retryMsg);
          continue;
        }
      }

      errors.push(firstMsg);
    }
  }

  throw new Error(
    errors[0] ?? "Não foi possível gerar o treino com os modelos Gemini.",
  );
}

export function createHandler(
  deps: HandlerDeps = {},
): (req: Request) => Promise<Response> {
  const fetchFn = deps.fetchFn ?? fetch;
  const getEnv = deps.getEnv ?? ((k: string) => Deno.env.get(k));
  const nowMs = deps.nowMs ?? (() => Date.now());

  return async (req: Request): Promise<Response> => {
    const corsHeaders = resolveCorsHeaders(req, getEnv);

    if (req.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    if (req.method !== "POST") {
      return jsonResponse(
        { error: "METHOD_NOT_ALLOWED", message: "Use POST." },
        405,
        corsHeaders,
      );
    }

    const contentLengthHeader = req.headers.get("content-length");
    if (contentLengthHeader) {
      const parsedLength = Number(contentLengthHeader);
      if (Number.isFinite(parsedLength) && parsedLength > MAX_REQUEST_BYTES) {
        return jsonResponse(
          {
            error: "PAYLOAD_TOO_LARGE",
            message: "Requisição excede o tamanho máximo permitido.",
          },
          413,
          corsHeaders,
        );
      }
    }

    const supabaseUrl = getEnv("SUPABASE_URL")?.trim() ?? "";
    const anonKey = getEnv("SUPABASE_ANON_KEY")?.trim() ??
      getEnv("SUPABASE_PUBLISHABLE_KEY")?.trim() ??
      "";

    if (!supabaseUrl || !anonKey) {
      return jsonResponse(
        {
          error: "SERVER_MISCONFIGURED",
          message: "Variáveis do Supabase ausentes no servidor.",
        },
        500,
        corsHeaders,
      );
    }

    const isDemoRequest =
      req.headers.get("x-liftr-demo")?.trim().toLowerCase() === "true";
    const authHeader = req.headers.get("Authorization")?.trim() ?? "";

    if (isDemoRequest) {
      const clientIp = extractClientIp(req);
      const rate = checkDemoRateLimit(clientIp, nowMs());
      if (!rate.allowed) {
        const waitMin = Math.max(1, Math.ceil(rate.retryAfterSeconds / 60));
        return jsonResponse(
          {
            error: "DEMO_RATE_LIMIT",
            message:
              `Limite da demo atingido (5 gerações por hora). Tente novamente em ~${waitMin} min ou instale o APK com sua própria conta.`,
          },
          429,
          corsHeaders,
          { "Retry-After": String(rate.retryAfterSeconds) },
        );
      }
    } else {
      if (!authHeader.toLowerCase().startsWith("bearer ")) {
        return jsonResponse(
          {
            error: "UNAUTHORIZED",
            message: "Faça login antes de gerar um treino com IA.",
          },
          401,
          corsHeaders,
        );
      }

      const isValidUser = await verifyAuthenticatedUser(
        fetchFn,
        supabaseUrl,
        anonKey,
        authHeader,
      );
      if (!isValidUser) {
        return jsonResponse(
          {
            error: "UNAUTHORIZED",
            message: "Sessão expirada. Entre novamente para usar a IA.",
          },
          401,
          corsHeaders,
        );
      }

      const userKey = await hashToken(authHeader);
      const userRate = checkUserRateLimit(userKey, nowMs());
      if (!userRate.allowed) {
        return jsonResponse(
          {
            error: "USER_RATE_LIMIT",
            message:
              "Muitas gerações em pouco tempo. Aguarde alguns minutos e tente novamente.",
          },
          429,
          corsHeaders,
          { "Retry-After": String(userRate.retryAfterSeconds) },
        );
      }
    }

    const geminiKey = sanitizeApiKey(getEnv("GEMINI_API_KEY") ?? "");
    if (!geminiKey) {
      return jsonResponse(
        {
          error: "GEMINI_KEY_NOT_CONFIGURED",
          message:
            "A chave GEMINI_API_KEY ainda não está configurada no Supabase.",
        },
        503,
        corsHeaders,
      );
    }

    let rawBodyText: string;
    try {
      rawBodyText = await req.text();
    } catch {
      return jsonResponse(
        {
          error: "BAD_REQUEST",
          message: "Não foi possível ler o corpo da requisição.",
        },
        400,
        corsHeaders,
      );
    }

    if (new TextEncoder().encode(rawBodyText).byteLength > MAX_REQUEST_BYTES) {
      return jsonResponse(
        {
          error: "PAYLOAD_TOO_LARGE",
          message: "Requisição excede o tamanho máximo permitido.",
        },
        413,
        corsHeaders,
      );
    }

    let bodyJson: unknown;
    try {
      bodyJson = JSON.parse(rawBodyText);
    } catch {
      return jsonResponse(
        {
          error: "BAD_REQUEST",
          message: "Corpo da requisição precisa ser JSON válido.",
        },
        400,
        corsHeaders,
      );
    }

    const reqParsed = GenerateWorkoutRequestSchema.safeParse(bodyJson);
    if (!reqParsed.success) {
      return jsonResponse(
        {
          error: "BAD_REQUEST",
          message: reqParsed.error.issues[0]?.message ?? "Parâmetros inválidos.",
        },
        400,
        corsHeaders,
      );
    }

    let catalog: CatalogExercise[];
    try {
      catalog = isDemoRequest
        ? await fetchPublicBaseCatalog(fetchFn, supabaseUrl, anonKey)
        : await fetchUserVisibleCatalog(
          fetchFn,
          supabaseUrl,
          anonKey,
          authHeader,
        );
    } catch (err) {
      console.error("[generate-workout-plan] catalog error:", err);
      return jsonResponse(
        {
          error: "CATALOG_ERROR",
          message: "Não foi possível consultar o catálogo de exercícios agora.",
        },
        502,
        corsHeaders,
      );
    }

    if (catalog.length === 0) {
      return jsonResponse(
        {
          error: "EMPTY_CATALOG",
          message:
            "Nenhum exercício disponível no catálogo para montar o treino.",
        },
        422,
        corsHeaders,
      );
    }

    const prompts = buildGeminiPrompts(reqParsed.data, catalog);

    try {
      const result = await generateWithFallbackModels({
        fetchFn,
        apiKey: geminiKey,
        system: prompts.system,
        user: prompts.user,
        catalog,
      });
      return jsonResponse(
        { plan: result.plan, model: result.model },
        200,
        corsHeaders,
      );
    } catch (err) {
      const rawMessage = err instanceof Error
        ? err.message
        : "Erro desconhecido.";
      console.error("[generate-workout-plan] generation failed:", rawMessage);
      const lower = rawMessage.toLowerCase();
      if (lower.includes("timed out") || lower.includes("abort")) {
        return jsonResponse(
          {
            error: "AI_TIMEOUT",
            message:
              "A IA demorou mais que o esperado para responder. Tente novamente em instantes.",
          },
          504,
          corsHeaders,
        );
      }
      if (
        rawMessage.includes("HTTP 429") ||
        lower.includes("quota") ||
        lower.includes("resource_exhausted")
      ) {
        return jsonResponse(
          {
            error: "AI_QUOTA_EXCEEDED",
            message:
              "A cota temporária da API Gemini foi atingida. Aguarde alguns instantes e tente novamente.",
          },
          429,
          corsHeaders,
        );
      }
      return jsonResponse(
        {
          error: "AI_GENERATION_FAILED",
          message:
            "Não foi possível gerar o treino com a IA agora. Tente novamente em instantes.",
        },
        502,
        corsHeaders,
      );
    }
  };
}

if (import.meta.main) {
  Deno.serve(createHandler());
}
