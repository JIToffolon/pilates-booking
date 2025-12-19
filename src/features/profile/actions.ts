"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { requireUser } from "../../features/auth/guards";
import { ProfileUpdateSchema } from "../..//features/profile/schemas";

const errUrl = (m: string) => `/profile?error=${encodeURIComponent(m)}`;
const okUrl = (m: string) => `/profile?success=${encodeURIComponent(m)}`;

export async function updateProfile(formData: FormData): Promise<void> {
  const parsed = ProfileUpdateSchema.safeParse({
    full_name: formData.get("full_name"),
    phone_e164: formData.get("phone_e164"),
  });

  if (!parsed.success) {
    redirect(errUrl(parsed.error.issues[0]?.message ?? "Datos inválidos"));
  }

  const { supabase, user } = await requireUser();

  const payload = {
    full_name: parsed.data.full_name?.trim() ? parsed.data.full_name.trim() : null,
    phone_e164: parsed.data.phone_e164?.trim() ? parsed.data.phone_e164.trim() : null,
  };

  const { error } = await supabase.from("profiles").update(payload).eq("id", user.id);
  if (error) redirect(errUrl(error.message));

  revalidatePath("/profile");
  redirect(okUrl("Perfil actualizado"));
}
