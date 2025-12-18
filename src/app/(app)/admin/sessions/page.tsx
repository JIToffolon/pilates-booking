import { requireAdmin } from "../../../../features/auth/guards";
import { createSession, deleteSession } from "../../../../features/classes/actions";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Button } from "@/components/ui/button";
import { formatAR } from "../../../../lib/datetime";
import Link from "next/link";

export default async function AdminSessionsPage({
    searchParams,
}: {
    searchParams?: Promise<{ error?: string; success?: string }>;
}) {

    const sp = await searchParams;

    const { supabase } = await requireAdmin();
    const errorMsg = sp?.error ? decodeURIComponent(sp.error) : null;
    const successMsg = sp?.success ?? null;
    const { data: sessions, error } = await supabase
        .from("sessions")
        .select("id,title,starts_at,cutoff_at,capacity,min_required,status,created_at")
        .order("starts_at", { ascending: true });

    return (
        <main className="p-6 space-y-6">
            <h1 className="text-xl font-semibold">Admin · Sesiones</h1>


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


            <Card>
                <CardHeader>
                    <CardTitle>Crear sesión</CardTitle>
                </CardHeader>
                <CardContent>
                    <form action={createSession} className="grid gap-4 max-w-xl">
                        <div className="grid gap-2">
                            <Label htmlFor="title">Título</Label>
                            <Input id="title" name="title" placeholder="Pilates" defaultValue="Pilates" />
                        </div>

                        <div className="grid gap-2">
                            <Label htmlFor="starts_date">Fecha inicio</Label>
                            <Input id="starts_date" name="starts_date" type="date" required />
                        </div>

                        <div className="grid gap-2">
                            <Label htmlFor="starts_hour">Hora inicio (01–24)</Label>
                            <select
                                id="starts_hour"
                                name="starts_hour"
                                className="h-10 rounded-md border bg-transparent px-3 text-sm"
                                defaultValue="19"
                            >
                                {Array.from({ length: 24 }, (_, i) => i + 1).map((h) => (
                                    <option key={h} value={h}>
                                        {String(h).padStart(2, "0")}:00
                                    </option>
                                ))}
                            </select>
                        </div>

                        <div className="grid gap-2">
                            <Label htmlFor="cutoff_date">Fecha cutoff</Label>
                            <Input id="cutoff_date" name="cutoff_date" type="date" required />
                        </div>

                        <div className="grid gap-2">
                            <Label htmlFor="cutoff_hour">Hora cutoff (01–24)</Label>
                            <select
                                id="cutoff_hour"
                                name="cutoff_hour"
                                className="h-10 rounded-md border bg-transparent px-3 text-sm"
                                defaultValue="17"
                            >
                                {Array.from({ length: 24 }, (_, i) => i + 1).map((h) => (
                                    <option key={h} value={h}>
                                        {String(h).padStart(2, "0")}:00
                                    </option>
                                ))}
                            </select>
                        </div>



                        <div className="grid grid-cols-2 gap-4">
                            <div className="grid gap-2">
                                <Label htmlFor="capacity">Capacity</Label>
                                <Input id="capacity" name="capacity" type="number" min={1} required />
                            </div>
                            <div className="grid gap-2">
                                <Label htmlFor="min_required">Min required</Label>
                                <Input id="min_required" name="min_required" type="number" min={1} required />
                            </div>
                        </div>

                        <div className="grid gap-2">
                            <Label htmlFor="notes">Notas</Label>
                            <Input id="notes" name="notes" placeholder="opcional" />
                        </div>

                        <Button type="submit">Crear</Button>
                    </form>
                </CardContent>
            </Card>

            <Card>
                <CardHeader>
                    <CardTitle>Listado</CardTitle>
                </CardHeader>
                <CardContent className="space-y-3">
                    {error && <p className="text-sm text-red-500">Error: {error.message}</p>}
                    {(sessions ?? []).length === 0 ? (
                        <p className="text-sm opacity-70">No hay sesiones.</p>
                    ) : (
                        <div className="space-y-2">
                            {(sessions ?? []).map((s) => (
                                <div key={s.id} className="flex items-center justify-between gap-3 border rounded-md p-3">
                                    <div className="min-w-0">
                                        <Link className="underline" href={`/admin/sessions/${s.id}`}>
                                            <p className="font-medium truncate">{s.title}</p>
                                        </Link>

                                        <p className="text-sm opacity-70 truncate">
                                            Inicio: {formatAR(s.starts_at)} · Cutoff: {formatAR(s.cutoff_at)} · cap {s.capacity} · min {s.min_required} · {s.status}
                                        </p>
                                    </div>
                                    <form action={deleteSession}>
                                        <input type="hidden" name="id" value={s.id} />
                                        <Button type="submit" variant="destructive">Borrar</Button>
                                    </form>
                                </div>
                            ))}
                        </div>
                    )}
                </CardContent>
            </Card>
        </main>
    );
}
