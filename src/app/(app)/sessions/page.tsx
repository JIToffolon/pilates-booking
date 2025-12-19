import { requireUser } from "../../../features/auth/guards";
import { bookSession, cancelBooking } from "../../../features/bookings/actions";
import { formatAR } from "../../../lib/datetime";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";

export default async function SessionsPage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string; success?: string }>;
}) {
  const sp = await searchParams;

  const { supabase, user } = await requireUser();

  const errorMsg = sp?.error ? decodeURIComponent(sp.error) : null;
  const successMsg = sp?.success ? decodeURIComponent(sp.success) : null;

  const { data: sessions, error } = await supabase
    .from("sessions")
    .select("id,title,starts_at,cutoff_at,capacity,min_required,status")
    .order("starts_at", { ascending: true })
    .limit(50);

  const list = sessions ?? [];
  const ids = list.map((s) => s.id);

  const { data: myBookings } = ids.length
    ? await supabase
        .from("bookings")
        .select("session_id")
        .eq("user_id", user.id)
        .in("session_id", ids)
    : { data: [] as Array<{ session_id: string }> };

  const bookedSet = new Set((myBookings ?? []).map((b) => b.session_id));
  const now = new Date();

  return (
    <main className="p-6 space-y-6">
      <h1 className="text-xl font-semibold">Sesiones</h1>

      {errorMsg && (
        <div className="border rounded-md p-3 text-sm">
          <span className="font-medium">Error:</span> {errorMsg}
        </div>
      )}
      {successMsg && (
        <div className="border rounded-md p-3 text-sm">
          OK: {successMsg}
        </div>
      )}

      {error && <p className="text-sm">Error: {error.message}</p>}

      {list.length === 0 ? (
        <p className="text-sm opacity-70">No hay sesiones.</p>
      ) : (
        <div className="space-y-3">
          {list.map((s) => {
            const booked = bookedSet.has(s.id);
            const cutoffPassed = now >= new Date(s.cutoff_at);
            const canBook = s.status === "scheduled" && !cutoffPassed;

            return (
              <Card key={s.id}>
                <CardHeader>
                  <CardTitle className="flex items-center justify-between gap-3">
                    <span className="truncate">{s.title}</span>
                    <span className="text-sm opacity-70">{s.status}</span>
                  </CardTitle>
                </CardHeader>
                <CardContent className="space-y-3">
                  <p className="text-sm opacity-80">
                    Inicio: {formatAR(s.starts_at)} · Cutoff: {formatAR(s.cutoff_at)}
                  </p>
                  <p className="text-sm opacity-80">
                    Cupo: {s.capacity} · Mínimo: {s.min_required}
                  </p>

                  {booked ? (
                    <form action={cancelBooking}>
                      <input type="hidden" name="session_id" value={s.id} />
                      <Button type="submit" variant="secondary">
                        Cancelar reserva
                      </Button>
                    </form>
                  ) : (
                    <form action={bookSession}>
                      <input type="hidden" name="session_id" value={s.id} />
                      <Button type="submit" disabled={!canBook}>
                        Reservar
                      </Button>
                      {!canBook && (
                        <p className="text-xs opacity-70 mt-2">
                          No se puede reservar (Horario de Cierre pasado o sesión no programada).
                        </p>
                      )}
                    </form>
                  )}
                </CardContent>
              </Card>
            );
          })}
        </div>
      )}
    </main>
  );
}
