import { z } from "npm:zod@3.23.8";
import {
  checkDemoRateLimit,
  DEMO_FALLBACK_CATALOG,
  extractClientIp,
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

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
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

function jsonResponse(
  body: unknown,
  status = 200,
  extraHeaders?: Record<string, string>,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: extraHeaders ? { ...CORS_HEADERS, ...extraHeaders } : CORS_HEADERS,
  });
}

function sanitizeApiKey(raw: string): string {
  return raw
    .trim()
    .replace(/^Bearer\s+/i, "")
    .replace(/^["']+|["']+$/g, "")
    .trim();
}

async function verifyAuthenticatedUser(
  supabaseUrl: string,
  anonKey: string,
  authHeader: string,
): Promise<boolean> {
  try {
    const resp = await fetch(`${supabaseUrl}/auth/v1/user`, {
      method: "GET",
      headers: {
        Authorization: authHeader,
        apikey: anonKey,
      },
    });
    return resp.ok;
  } catch {
    return false;
  }
}

async function fetchUserVisibleCatalog(
  supabaseUrl: string,
  anonKey: string,
  authHeader: string,
): Promise<CatalogExercise[]> {
  const endpoint =
    `${supabaseUrl}/rest/v1/exercises` +
    "?select=id,name,primary_muscle_group,equipment,movement_pattern" +
    "&deleted_at=is.null&order=name.asc&limit=300";

  const resp = await fetch(endpoint, {
    method: "GET",
    headers: {
      Authorization: authHeader,
      apikey: anonKey,
      Accept: "application/json",
    },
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
  supabaseUrl: string,
  anonKey: string,
): Promise<CatalogExercise[]> {
  try {
    const endpoint =
      `${supabaseUrl}/rest/v1/exercises` +
      "?select=id,name,primary_muscle_group,equipment,movement_pattern" +
      "&deleted_at=is.null&is_custom=eq.false&order=name.asc&limit=300";

    const resp = await fetch(endpoint, {
      method: "GET",
      headers: {
        Authorization: `Bearer ${anonKey}`,
        apikey: anonKey,
        Accept: "application/json",
      },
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
  apiKey: string,
): Promise<GeminiModelDescriptor[]> {
  try {
    const url =
      `${GEMINI_BASE_URL}/models?pageSize=100&key=${encodeURIComponent(apiKey)}`;
    const resp = await fetch(url, {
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
  const url =
    `${GEMINI_BASE_URL}/models/${cleanModel}:generateContent` +
    `?key=${encodeURIComponent(params.apiKey)}`;

  const generationConfig: Record<string, unknown> = {
    temperature: params.temperature,
  };
  if (params.useJsonMimeType) {
    generationConfig.responseMimeType = "application/json";
  }
  if (params.disableThinking) {
    const lowerModel = cleanModel.toLowerCase();
    if (lowerModel.startsWith("gemini-2.5")) {
      generationConfig.thinkingConfig = { thinkingBudget: 0 };
    } else if (
      lowerModel.startsWith("gemini-3") ||
      lowerModel.startsWith("gemini-4")
    ) {
      generationConfig.thinkingConfig = { thinkingLevel: "minimal" };
    }
  }

  const resp = await fetch(url, {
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
    signal: AbortSignal.timeout(25_000),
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
  apiKey: string;
  system: string;
  user: string;
  catalog: readonly CatalogExercise[];
}): Promise<{ plan: GroundedPlan; model: string }> {
  const discovered = await discoverModelsForKey(params.apiKey);
  const candidates = rankGeminiCandidateModels(discovered).slice(0, 4);
  const errors: string[] = [];

  for (const modelId of candidates) {
    try {
      const plan = await callGeminiModelOnce({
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

      // If the model exists (not 404/401/403) and did not time out, retry once
      // without responseMimeType / thinkingConfig before falling back.
      const isNotFoundOrAuth =
        firstMsg.includes("HTTP 404") ||
        firstMsg.includes("HTTP 401") ||
        firstMsg.includes("HTTP 403");
      const lowerFirst = firstMsg.toLowerCase();
      const isTimeout =
        lowerFirst.includes("timed out") || lowerFirst.includes("abort");

      if (!isNotFoundOrAuth && !isTimeout) {
        try {
          const plan = await callGeminiModelOnce({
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

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }

  if (req.method !== "POST") {
    return jsonResponse(
      { error: "METHOD_NOT_ALLOWED", message: "Use POST." },
      405,
    );
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL")?.trim() ?? "";
  const anonKey =
    Deno.env.get("SUPABASE_ANON_KEY")?.trim() ??
    Deno.env.get("SUPABASE_PUBLISHABLE_KEY")?.trim() ??
    "";

  if (!supabaseUrl || !anonKey) {
    return jsonResponse(
      {
        error: "SERVER_MISCONFIGURED",
        message: "Variáveis do Supabase ausentes no servidor.",
      },
      500,
    );
  }

  const isDemoRequest =
    req.headers.get("x-liftr-demo")?.trim().toLowerCase() === "true";
  const authHeader = req.headers.get("Authorization")?.trim() ?? "";

  if (isDemoRequest) {
    const clientIp = extractClientIp(req);
    const rate = checkDemoRateLimit(clientIp);
    if (!rate.allowed) {
      const waitMin = Math.max(1, Math.ceil(rate.retryAfterSeconds / 60));
      return jsonResponse(
        {
          error: "DEMO_RATE_LIMIT",
          message:
            `Limite da demo atingido (5 gerações por hora). Tente novamente em ~${waitMin} min ou instale o APK com sua própria conta.`,
        },
        429,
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
      );
    }

    const isValidUser = await verifyAuthenticatedUser(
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
      );
    }
  }

  const geminiKey = sanitizeApiKey(Deno.env.get("GEMINI_API_KEY") ?? "");
  if (!geminiKey) {
    return jsonResponse(
      {
        error: "GEMINI_KEY_NOT_CONFIGURED",
        message:
          "A chave GEMINI_API_KEY ainda não está configurada no Supabase.",
      },
      503,
    );
  }

  let bodyJson: unknown;
  try {
    bodyJson = await req.json();
  } catch {
    return jsonResponse(
      {
        error: "BAD_REQUEST",
        message: "Corpo da requisição precisa ser JSON válido.",
      },
      400,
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
    );
  }

  let catalog: CatalogExercise[];
  try {
    catalog = isDemoRequest
      ? await fetchPublicBaseCatalog(supabaseUrl, anonKey)
      : await fetchUserVisibleCatalog(supabaseUrl, anonKey, authHeader);
  } catch (err) {
    const message = err instanceof Error
      ? err.message
      : "Erro ao consultar exercícios.";
    return jsonResponse({ error: "CATALOG_ERROR", message }, 502);
  }

  if (catalog.length === 0) {
    return jsonResponse(
      {
        error: "EMPTY_CATALOG",
        message: "Nenhum exercício disponível no catálogo para montar o treino.",
      },
      422,
    );
  }

  const prompts = buildGeminiPrompts(reqParsed.data, catalog);

  try {
    const result = await generateWithFallbackModels({
      apiKey: geminiKey,
      system: prompts.system,
      user: prompts.user,
      catalog,
    });
    return jsonResponse({ plan: result.plan, model: result.model }, 200);
  } catch (err) {
    const message = err instanceof Error
      ? err.message
      : "Não foi possível gerar o treino com a IA agora.";
    const lower = message.toLowerCase();
    if (lower.includes("timed out") || lower.includes("abort")) {
      return jsonResponse(
        {
          error: "AI_TIMEOUT",
          message:
            "A IA demorou mais que o esperado para responder. Tente novamente em instantes.",
        },
        504,
      );
    }
    if (
      message.includes("HTTP 429") ||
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
      );
    }
    return jsonResponse({ error: "AI_GENERATION_FAILED", message }, 502);
  }
});
