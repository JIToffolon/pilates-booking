"use server";

import { redirect } from "next/navigation";
import { z } from "zod";
import { createClient } from "../../../lib/supabase/server";

const Schema = z.object({
  email: z.email(),
  password: z.string().min(6),
});

export async function signup(formData: FormData) {
  const parsed = Schema.safeParse({
    email: formData.get("email"),
    password: formData.get("password"),
  });

  if (!parsed.success) redirect("/signup?error=invalid");

  const supabase = await createClient();
  const { error } = await supabase.auth.signUp({
    email: parsed.data.email,
    password: parsed.data.password,
  });

  if (error) redirect("/signup?error=auth");

  redirect("/dashboard");
}