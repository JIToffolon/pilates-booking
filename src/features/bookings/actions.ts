"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { z } from "zod";
import { requireUser } from "../../features/auth/guards";

const errUrl = (message: string) => `/sessions?error=${encodeURIComponent(message)}`;
const okUrl = (message: string) => `/sessions?success=${encodeURIComponent(message)}`;

const Schema = z.object({
  session_id: z.uuid(),
});

export async function bookSession(formData: FormData): Promise<void> {
  const parsed = Schema.safeParse({ session_id: formData.get("session_id") });
  if (!parsed.success) redirect(errUrl("Sesión inválida"));

  const { supabase } = await requireUser();

  const { error } = await supabase.rpc("book_session", {
    p_session_id: parsed.data.session_id,
  });

  if (error) redirect(errUrl(error.message));

  revalidatePath("/sessions");
  redirect(okUrl("Reserva creada"));
}

export async function cancelBooking(formData: FormData): Promise<void> {
  const parsed = Schema.safeParse({ session_id: formData.get("session_id") });
  if (!parsed.success) redirect(errUrl("Sesión inválida"));

  const { supabase } = await requireUser();

  const { error } = await supabase.rpc("cancel_session_booking", {
    p_session_id: parsed.data.session_id,
  });

  if (error) redirect(errUrl(error.message));

  revalidatePath("/sessions");
  redirect(okUrl("Reserva cancelada"));
}
