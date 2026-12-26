"use server"

import { revalidatePath } from "next/cache"
import { createClient } from "@/lib/supabase/server"
import { TAHAP_VERIFIKASI } from "@/components/ui/StatusBadge"
import { pesanDb } from "@/lib/data"
import type { Hasil } from "@/lib/actions/inventori"

const teks = (f: FormData, k: string) => String(f.get(k) ?? "").trim()
const atauNull = (v: string) => (v === "" ? null : v)

export async function buatBatch(_sebelumnya: Hasil | undefined, f: FormData): Promise<Hasil> {
  const mesin = teks(f, "mesin")
  if (mesin.length < 2) return { error: "Nama mesin autoklaf wajib diisi." }

  const alatIds = f.getAll("alat_ids").map(String).filter(Boolean)
  const supabase = await createClient()
  const { data, error } = await supabase.rpc("api_buat_batch", {
    p_mesin: mesin,
    p_alat_ids: alatIds,
    p_catatan: atauNull(teks(f, "catatan")),
  })

  if (error) return { error: pesanDb(error.message) }

  revalidatePath("/batch-sterilisasi")
  revalidatePath("/status-alat")
  const id = (data as { id?: string })?.id
  return { tujuan: id ? `/detail-batch?id=${id}` : "/batch-sterilisasi?status=dibuat" }
}

export async function majukanBatch(f: FormData): Promise<{ tujuan: string }> {
  const supabase = await createClient()
  const { error } = await supabase.rpc("api_majukan_batch", {
    p_batch: teks(f, "batch_id"),
    p_tahap: teks(f, "tahap"),
    p_catatan: atauNull(teks(f, "catatan")),
  })
  const id = teks(f, "batch_id")
  if (error) return { tujuan: `/detail-batch?id=${id}&error=${encodeURIComponent(pesanDb(error.message))}` }
  revalidatePath("/batch-sterilisasi")
  revalidatePath("/detail-batch")
  revalidatePath("/status-alat")
  return { tujuan: `/detail-batch?id=${id}&status=maju` }
}

export async function verifikasiBatch(f: FormData): Promise<{ tujuan: string }> {
  const id = teks(f, "batch_id")
  const tolak = (pesan: string) => ({ tujuan: `/detail-batch?id=${id}&error=${encodeURIComponent(pesan)}` })

  const bowie = teks(f, "bowie")
  const biologis = teks(f, "biologis")
  const catatan = teks(f, "catatan")
  if (![bowie, biologis].every((v) => v === "true" || v === "false")) {
    return tolak("Hasil kedua uji wajib diisi.")
  }
  if ((bowie === "false" || biologis === "false") && !catatan) {
    return tolak("Catatan wajib diisi jika salah satu uji tidak lulus.")
  }

  const supabase = await createClient()
  const { data: batch, error: galatBaca } = await supabase
    .from("batch_sterilisasi")
    .select("tahap")
    .eq("id", id)
    .maybeSingle()
  if (galatBaca) return tolak(pesanDb(galatBaca.message))
  if (!batch) return tolak("Batch tidak ditemukan.")
  if (!TAHAP_VERIFIKASI.includes(batch.tahap)) {
    return tolak("Verifikasi hanya dapat diisi pada tahap pendinginan atau penyimpanan.")
  }

  const { error } = await supabase.rpc("api_verifikasi_batch", {
    p_batch: id,
    p_bowie: bowie === "true",
    p_biologis: biologis === "true",
    p_catatan: atauNull(catatan),
  })
  if (error) return tolak(pesanDb(error.message))
  revalidatePath("/batch-sterilisasi")
  revalidatePath("/detail-batch")
  revalidatePath("/status-alat")
  revalidatePath("/dashboard")
  return { tujuan: `/detail-batch?id=${id}&status=verifikasi` }
}