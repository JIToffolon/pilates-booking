import { requireUser } from "../../../features/auth/guards";
import { updateProfile } from "../../../features/profile/actions";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Button } from "@/components/ui/button";

export default async function ProfilePage({
  searchParams,
}: {
  searchParams: Promise<{ error?: string; success?: string }>;
}) {
  const sp = await searchParams;

  const { supabase, user } = await requireUser();

  const errorMsg = sp?.error ? decodeURIComponent(sp.error) : null;
  const successMsg = sp?.success ? decodeURIComponent(sp.success) : null;

  const { data: profile } = await supabase
    .from("profiles")
    .select("full_name, phone_e164, role")
    .eq("id", user.id)
    .single();

  return (
    <main className="p-6 space-y-6">
      <h1 className="text-xl font-semibold">Mi perfil</h1>

      {errorMsg && (
        <div className="border rounded-md p-3 text-sm">
          <span className="font-medium">Error:</span> {errorMsg}
        </div>
      )}
      {successMsg && <div className="border rounded-md p-3 text-sm">OK: {successMsg}</div>}

      <Card className="max-w-xl">
        <CardHeader>
          <CardTitle>Datos</CardTitle>
        </CardHeader>
        <CardContent>
          <form action={updateProfile} className="space-y-4">
            <div className="space-y-2">
              <Label htmlFor="full_name">Nombre</Label>
              <Input
                id="full_name"
                name="full_name"
                defaultValue={profile?.full_name ?? ""}
                placeholder="Tu nombre"
              />
            </div>

            <div className="space-y-2">
              <Label htmlFor="phone_e164">Teléfono (E.164)</Label>
              <Input
                id="phone_e164"
                name="phone_e164"
                defaultValue={profile?.phone_e164 ?? ""}
                placeholder="+5491122334455"
              />
              <p className="text-xs opacity-70">
                Ejemplo Argentina: +54 + código de área + número (sin 0 ni 15).
              </p>
            </div>

            <div className="text-xs opacity-70">Rol: {profile?.role ?? "—"}</div>

            <Button type="submit">Guardar</Button>
          </form>
        </CardContent>
      </Card>
    </main>
  );
}
