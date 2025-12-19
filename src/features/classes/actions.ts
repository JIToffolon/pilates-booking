"use server";
import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { SessionCreateSchema } from "../../features/classes/schemas";
import { requireAdmin } from "../../features/auth/guards";


const errUrl = (message: string) =>
  `/admin/sessions?error=${encodeURIComponent(message)}`;

function addOneDay(dateStr: string) {
  // dateStr: YYYY-MM-DD
  const d = new Date(`${dateStr}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + 1);
  return d.toISOString().slice(0, 10); // YYYY-MM-DD
}

function buildIso(dateStr: string, timeStr: string, offset = "-03:00") {
  const [hour, minute] = timeStr.split(":").map(Number);

  // 24:00 => 00:00 del día siguiente
  if (hour === 24) {
    const next = addOneDay(dateStr);
    return `${next}T00:00:00${offset}`;
  }

  const hh = String(hour).padStart(2, "0");
  const mm = String(minute).padStart(2, "0");
  return `${dateStr}T${hh}:${mm}:00${offset}`;
}



export async function createSession(formData: FormData): Promise<void> {
  const parsed = SessionCreateSchema.safeParse({
    title: formData.get("title"),
    starts_date: formData.get("starts_date"),
    starts_time: formData.get("starts_time"),
    cutoff_date: formData.get("cutoff_date"),
    cutoff_time: formData.get("cutoff_time"),
    capacity: formData.get("capacity"),
    min_required: formData.get("min_required"),
    notes: formData.get("notes"),
  });


  if (!parsed.success) redirect(errUrl(parsed.error.issues[0]?.message ?? "Datos inválidos"));

  const starts_at = buildIso(parsed.data.starts_date, parsed.data.starts_time);
  const cutoff_at = buildIso(parsed.data.cutoff_date, parsed.data.cutoff_time);

  if (new Date(cutoff_at) > new Date(starts_at)) redirect(errUrl("cutoff debe ser <= starts"));
  if (parsed.data.min_required > parsed.data.capacity) redirect(errUrl("min_required debe ser <= capacity"));

  const { supabase } = await requireAdmin();

  const { error } = await supabase.from("sessions").insert({
    title: parsed.data.title,
    starts_at,
    cutoff_at,
    capacity: parsed.data.capacity,
    min_required: parsed.data.min_required,
    notes: parsed.data.notes || null,
  });

  if (error) redirect(errUrl(error.message));

  revalidatePath("/admin/sessions");
  redirect("/admin/sessions?success=created");
}

export async function deleteSession(formData: FormData): Promise<void> {
  const id = String(formData.get("id") ?? "");
  if (!id) redirect(errUrl("Missing id"));

  const { supabase } = await requireAdmin();

  const { error } = await supabase.from("sessions").delete().eq("id", id);
  if (error) redirect(errUrl(error.message));

  revalidatePath("/admin/sessions");
  redirect("/admin/sessions?success=deleted");
}