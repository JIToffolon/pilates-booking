import { z } from "zod";

const DateSchema = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Fecha inválida (YYYY-MM-DD)");

const TimeSchema = z
  .string()
  .regex(/^([0-1]?\d|2[0-4]):[0-5]\d$/, "Hora inválida (HH:MM)")
  .refine((t) => {
    const [h, m] = t.split(":").map(Number);
    // 00:xx no permitido (querés 01–24)
    if (h === 0) return false;
    // 24:00 permitido, 24:xx no
    if (h === 24) return m === 0;
    return h >= 1 && h <= 23;
  }, "Rango permitido: 01:00 a 24:00 (24:00 solo)");

// 👇
export const SessionCreateSchema = z.object({
  title: z.string().min(1).max(80).default("Pilates"),

  starts_date: DateSchema,
  starts_time: TimeSchema,

  cutoff_date: DateSchema,
  cutoff_time: TimeSchema,

  capacity: z.coerce.number().int().min(1).max(100),
  min_required: z.coerce.number().int().min(1).max(100),

  notes: z.string().max(500).optional().or(z.literal("")),
});

export type SessionCreateInput = z.infer<typeof SessionCreateSchema>;
