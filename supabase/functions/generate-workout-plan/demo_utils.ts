import type { CatalogExercise } from "./grounding.ts";

export const DEMO_RATE_LIMIT_MAX = 5;
export const DEMO_GLOBAL_RATE_LIMIT_MAX = 60;
export const DEMO_MAX_BUCKETS = 500;
export const USER_RATE_LIMIT_MAX = 20;
export const DEMO_RATE_LIMIT_WINDOW_MS = 60 * 60 * 1000;

const demoRateBuckets = new Map<string, number[]>();
const demoGlobalBucket: number[] = [];
const userRateBuckets = new Map<string, number[]>();

export function resetDemoRateLimiter(): void {
  demoRateBuckets.clear();
  demoGlobalBucket.length = 0;
  userRateBuckets.clear();
}

export function buildFastThinkingConfig(
  modelId: string,
): Record<string, unknown> | undefined {
  const clean = modelId.trim().replace(/^models\//i, "").toLowerCase();
  if (clean.startsWith("gemini-2.5")) {
    return { thinkingBudget: 0 };
  }
  if (clean.startsWith("gemini-3") || clean.startsWith("gemini-4")) {
    return { thinkingLevel: "LOW" };
  }
  return undefined;
}

export function shouldRetrySameModel(errorMessage: string): boolean {
  const lower = errorMessage.toLowerCase();
  if (
    lower.includes("http 404") ||
    lower.includes("http 401") ||
    lower.includes("http 403") ||
    lower.includes("http 429") ||
    lower.includes("quota") ||
    lower.includes("resource_exhausted") ||
    lower.includes("timed out") ||
    lower.includes("abort")
  ) {
    return false;
  }
  return true;
}

export function extractClientIp(req: Request): string {
  // Prefer platform-set headers before x-forwarded-for, and use the rightmost
  // non-empty hop in x-forwarded-for to reduce naive client spoofing.
  const cfIp = req.headers.get("cf-connecting-ip")?.trim();
  if (cfIp) return cfIp;
  const realIp = req.headers.get("x-real-ip")?.trim();
  if (realIp) return realIp;
  const forwarded = req.headers.get("x-forwarded-for");
  if (forwarded) {
    const hops = forwarded.split(",").map((h) => h.trim()).filter(Boolean);
    const rightmost = hops.at(-1);
    if (rightmost) return rightmost;
  }
  return "unknown";
}

function checkBucket(
  buckets: Map<string, number[]>,
  key: string,
  nowMs: number,
  maxRequests: number,
  windowMs: number,
): { allowed: boolean; remaining: number; retryAfterSeconds: number } {
  const cutoff = nowMs - windowMs;
  const existing = buckets.get(key) ?? [];
  const active = existing.filter((ts) => ts > cutoff);

  if (active.length >= maxRequests) {
    const oldest = active[0] ?? nowMs;
    const retryAfterSeconds = Math.max(
      1,
      Math.ceil((oldest + windowMs - nowMs) / 1000),
    );
    buckets.set(key, active);
    return { allowed: false, remaining: 0, retryAfterSeconds };
  }

  active.push(nowMs);
  if (buckets.has(key)) {
    buckets.delete(key);
  }
  buckets.set(key, active);

  // Bounded LRU-like eviction prevents unbounded memory growth under IP churn.
  if (buckets.size > DEMO_MAX_BUCKETS) {
    for (const [k, timestamps] of buckets.entries()) {
      if (timestamps.every((ts) => ts <= cutoff)) {
        buckets.delete(k);
      }
    }
    while (buckets.size > DEMO_MAX_BUCKETS) {
      const oldestKey = buckets.keys().next().value;
      if (oldestKey === undefined) break;
      buckets.delete(oldestKey);
    }
  }

  return {
    allowed: true,
    remaining: Math.max(0, maxRequests - active.length),
    retryAfterSeconds: 0,
  };
}

export function checkDemoRateLimit(
  ip: string,
  nowMs = Date.now(),
  maxRequests = DEMO_RATE_LIMIT_MAX,
  windowMs = DEMO_RATE_LIMIT_WINDOW_MS,
  globalMax = DEMO_GLOBAL_RATE_LIMIT_MAX,
): { allowed: boolean; remaining: number; retryAfterSeconds: number } {
  const cutoff = nowMs - windowMs;
  const activeGlobal = demoGlobalBucket.filter((ts) => ts > cutoff);
  demoGlobalBucket.length = 0;
  demoGlobalBucket.push(...activeGlobal);

  if (demoGlobalBucket.length >= globalMax) {
    const oldest = demoGlobalBucket[0] ?? nowMs;
    const retryAfterSeconds = Math.max(
      1,
      Math.ceil((oldest + windowMs - nowMs) / 1000),
    );
    return { allowed: false, remaining: 0, retryAfterSeconds };
  }

  const perIp = checkBucket(demoRateBuckets, ip, nowMs, maxRequests, windowMs);
  if (perIp.allowed) {
    demoGlobalBucket.push(nowMs);
  }
  return perIp;
}

export function checkUserRateLimit(
  userKey: string,
  nowMs = Date.now(),
  maxRequests = USER_RATE_LIMIT_MAX,
  windowMs = DEMO_RATE_LIMIT_WINDOW_MS,
): { allowed: boolean; remaining: number; retryAfterSeconds: number } {
  return checkBucket(userRateBuckets, userKey, nowMs, maxRequests, windowMs);
}

export const DEMO_FALLBACK_CATALOG: readonly CatalogExercise[] = [
  {
    id: "e3eeecf9-33fb-4460-b777-022605a2e1d9",
    name: "Supino Reto com Barra",
    primary_muscle_group: "chest",
    equipment: "barbell",
    movement_pattern: "horizontal_push",
  },
  {
    id: "0ca56a7c-6882-43a4-818e-f10e88218572",
    name: "Supino Inclinado com Halteres",
    primary_muscle_group: "chest",
    equipment: "dumbbell",
    movement_pattern: "horizontal_push",
  },
  {
    id: "1b5c8bf3-7291-4bbd-81b5-5abb7c656dc5",
    name: "Crossover no Cabo",
    primary_muscle_group: "chest",
    equipment: "cable",
    movement_pattern: "isolation",
  },
  {
    id: "10209d56-dab0-4b41-acc5-e2137abb3140",
    name: "Remada Curvada com Barra",
    primary_muscle_group: "back",
    equipment: "barbell",
    movement_pattern: "horizontal_pull",
  },
  {
    id: "7c8ef3cf-c3fc-4f9a-ae36-64dfb20b79aa",
    name: "Puxada na Frente",
    primary_muscle_group: "back",
    equipment: "cable",
    movement_pattern: "vertical_pull",
  },
  {
    id: "288ccd83-cbd6-4687-ad17-3da2603084e9",
    name: "Remada na Polia Baixa",
    primary_muscle_group: "back",
    equipment: "cable",
    movement_pattern: "horizontal_pull",
  },
  {
    id: "bcc872bb-e208-4a02-baef-91b311a112c2",
    name: "Agachamento com Barra",
    primary_muscle_group: "quadriceps",
    equipment: "barbell",
    movement_pattern: "squat",
  },
  {
    id: "d14ef1c1-5db2-4f0b-8e01-3a6f447d1600",
    name: "Leg Press 45°",
    primary_muscle_group: "quadriceps",
    equipment: "machine",
    movement_pattern: "squat",
  },
  {
    id: "144ac098-25b0-4e0d-9791-b7b24b74ea9c",
    name: "Extensão de Pernas",
    primary_muscle_group: "quadriceps",
    equipment: "machine",
    movement_pattern: "isolation",
  },
  {
    id: "44523a6f-a4dd-4141-81df-3c4139e72b8b",
    name: "Levantamento Terra Romeno",
    primary_muscle_group: "hamstrings",
    equipment: "barbell",
    movement_pattern: "hip_hinge",
  },
  {
    id: "5062e81e-2c0c-4506-bbde-004162de4607",
    name: "Cadeira Flexora",
    primary_muscle_group: "hamstrings",
    equipment: "machine",
    movement_pattern: "isolation",
  },
  {
    id: "82f1db74-e3fe-4d03-9fa4-5c0f11a0470e",
    name: "Hip Thrust",
    primary_muscle_group: "glutes",
    equipment: "barbell",
    movement_pattern: "hip_hinge",
  },
  {
    id: "caf13084-e309-4bab-b9af-a0668fcdf5b2",
    name: "Panturrilha em Pé na Máquina",
    primary_muscle_group: "calves",
    equipment: "machine",
    movement_pattern: "isolation",
  },
  {
    id: "890d8920-68d0-48e8-81a0-c04788d4f898",
    name: "Desenvolvimento com Halteres",
    primary_muscle_group: "anterior_deltoid",
    equipment: "dumbbell",
    movement_pattern: "vertical_push",
  },
  {
    id: "a1d63696-e050-4b6c-a955-b768bf9bb91c",
    name: "Elevação Lateral com Halteres",
    primary_muscle_group: "lateral_deltoid",
    equipment: "dumbbell",
    movement_pattern: "isolation",
  },
  {
    id: "96aaae61-e34b-41a4-8763-46b80005fba8",
    name: "Rosca Direta com Barra",
    primary_muscle_group: "biceps",
    equipment: "barbell",
    movement_pattern: "isolation",
  },
  {
    id: "3820d5b0-f4ff-48b1-97b5-124a4bdf0efe",
    name: "Tríceps Pulley",
    primary_muscle_group: "triceps",
    equipment: "cable",
    movement_pattern: "isolation",
  },
  {
    id: "27c500f9-0ff5-4d9e-a1b1-ca5cf1c1f5a0",
    name: "Abdominal na Polia",
    primary_muscle_group: "abs",
    equipment: "cable",
    movement_pattern: "isolation",
  },
  {
    id: "00000000-0000-4000-8000-000000000035",
    name: "Esteira / Cardio",
    primary_muscle_group: "cardio",
    equipment: "machine",
    movement_pattern: "cardio",
  },
];
