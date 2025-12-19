import { z } from "zod";

const PhoneE164 = z
  .string()
  .regex(/^\+[1-9]\d{1,14}$/, "Teléfono inválido (formato E.164, ej +5491122334455)");

export const ProfileUpdateSchema = z.object({
  full_name: z.string().trim().min(2, "Nombre muy corto").max(80, "Nombre muy largo").optional().or(z.literal("")),
  phone_e164: PhoneE164.optional().or(z.literal("")),
});

export type ProfileUpdateInput = z.infer<typeof ProfileUpdateSchema>;
