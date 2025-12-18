import { z } from "zod";

const DateSchema = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, "Fecha inválida (YYYY-MM-DD)");

const HourSchema = z.coerce.number().int().min(1).max(24);

export const SessionCreateSchema = z.object({
  title: z.string().min(1).max(80).default("Pilates"),

  starts_date: DateSchema,
  starts_hour: HourSchema,

  cutoff_date: DateSchema,
  cutoff_hour: HourSchema,

  capacity: z.coerce.number().int().min(1).max(100),
  min_required: z.coerce.number().int().min(1).max(100),

  notes: z.string().max(500).optional().or(z.literal("")),
});

export type SessionCreateInput = z.infer<typeof SessionCreateSchema>;
