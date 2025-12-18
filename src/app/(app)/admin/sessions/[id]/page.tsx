import Link from "next/link";
import { notFound } from "next/navigation";
import { requireAdmin } from "../../../../../features/auth/guards";
import { formatAR } from "../../../../../lib/datetime";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";

export default async function AdminSessionDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;

  const { supabase } = await requireAdmin();

  const { data: session, error: sessionError } = await supabase
    .from("sessions")
    .select("id,title,starts_at,cutoff_at,capacity,min_required,status,notes,created_at")
    .eq("id", id)
    .single();

  if (sessionError || !session) notFound();

  const { data: bookings, error: bookingsError } = await supabase
    .from("bookings")
    .select("id,created_at,user_id")
    .eq("session_id", id)
    .order("created_at", { ascending: true });

  const safeBookings = bookings ?? [];
  const userIds = Array.from(new Set(safeBookings.map((b) => b.user_id)));

  const { data: profiles } = userIds.length
    ? await supabase
        .from("profiles")
        .select("id,full_name,phone_e164")
        .in("id", userIds)
    : { data: [] as Array<{ id: string; full_name: string | null; phone_e164: string | null }> };

  const profileById = new Map((profiles ?? []).map((p) => [p.id, p]));
  const enrolled = safeBookings.length;
  const meetsMin = enrolled >= session.min_required;

  return (
    <main className="p-6 space-y-6">
      <div className="flex items-center justify-between gap-3">
        <div>
          <h1 className="text-xl font-semibold">{session.title}</h1>
          <p className="text-sm opacity-70">
            Inicio: {formatAR(session.starts_at)} · Cutoff: {formatAR(session.cutoff_at)}
          </p>
        </div>

        <Link className="text-sm underline opacity-80" href="/admin/sessions">
          Volver
        </Link>
      </div>

      <Card>
        <CardHeader>
          <CardTitle>Resumen</CardTitle>
        </CardHeader>
        <CardContent className="space-y-2 text-sm">
          <p>
            Estado: <span className="font-medium">{session.status}</span>
          </p>
          <p>
            Inscriptos: <span className="font-medium">{enrolled}</span> / {session.capacity} ·
            Mínimo: {session.min_required} ·{" "}
            <span className="font-medium">{meetsMin ? "Cumple mínimo" : "No cumple mínimo"}</span>
          </p>
          {session.notes ? <p>Notas: {session.notes}</p> : null}
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>Reservas</CardTitle>
        </CardHeader>
        <CardContent className="space-y-3">
          {bookingsError && <p className="text-sm">Error: {bookingsError.message}</p>}

          {safeBookings.length === 0 ? (
            <p className="text-sm opacity-70">Todavía no hay reservas.</p>
          ) : (
            <div className="space-y-2">
              {safeBookings.map((b) => {
                const p = profileById.get(b.user_id);
                return (
                  <div key={b.id} className="border rounded-md p-3">
                    <p className="font-medium">
                      {p?.full_name || "Sin nombre"}{" "}
                      <span className="text-sm opacity-70">({b.user_id})</span>
                    </p>
                    <p className="text-sm opacity-70">
                      Tel: {p?.phone_e164 || "—"} · Reservó: {formatAR(b.created_at)}
                    </p>
                  </div>
                );
              })}
            </div>
          )}
        </CardContent>
      </Card>
    </main>
  );
}
