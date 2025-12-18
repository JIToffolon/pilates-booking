import { redirect } from "next/navigation";
import { createClient } from "../../../lib/supabase/server";

export default async function DashboardPage() {
  const supabase = await createClient();
  const { data } = await supabase.auth.getUser();

  if (!data.user) redirect("/login");

  return (
    <main className="p-6">
      <h1 className="text-xl font-semibold">Dashboard</h1>
      <p className="mt-2 text-sm opacity-80">Logueado como: {data.user.email}</p>
    </main>
  );
}
