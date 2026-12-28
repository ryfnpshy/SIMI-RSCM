import { clsx, type ClassValue } from "clsx"
import { twMerge } from "tailwind-merge"

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs))
}

export function inisial(nama: string) {
  return nama
    .split(/[\s,]+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((bagian) => bagian[0]?.toUpperCase() ?? "")
    .join("")
}

export function rupiah(nilai: number) {
  return new Intl.NumberFormat("id-ID").format(nilai)
}

/** Satu-satunya pemformat tanggal/jam untuk tampilan: selalu WIB, apa pun zona waktu server atau browser. */
export function formatWib(nilai: string | Date | null | undefined, opsi: Intl.DateTimeFormatOptions) {
  if (!nilai) return "—"
  return new Intl.DateTimeFormat("id-ID", { ...opsi, timeZone: "Asia/Jakarta" }).format(new Date(nilai))
}

export function tanggalSingkat(nilai: string | null | undefined) {
  return formatWib(nilai, { day: "2-digit", month: "short", year: "numeric" })
}

/** Tanggal dan jam, mis. "26 Des 2026, 08.30 WIB". */
export function waktuWib(nilai: string | Date | null | undefined, gaya: "short" | "medium" | "long" = "medium") {
  if (!nilai) return "—"
  return `${formatWib(nilai, { dateStyle: gaya, timeStyle: "short" })} WIB`
}

/** Tanggal hari ini menurut WIB (YYYY-MM-DD), sama dengan `hari_ini_wib()` di database. */
export function hariIniWib() {
  return new Intl.DateTimeFormat("sv-SE", { timeZone: "Asia/Jakarta" }).format(new Date())
}

/**
 * Bentuk UUID yang diterima Postgres. Versinya sengaja tidak diperiksa karena id
 * di data awal (mis. 11111111-1111-1111-1111-111111111111) bukan UUID berversi baku.
 */
export function idValid(nilai: unknown): nilai is string {
  return typeof nilai === "string" && /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(nilai)
}

/** Tanggal YYYY-MM-DD yang benar-benar ada di kalender. */
export function tanggalValid(nilai: unknown): nilai is string {
  if (typeof nilai !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(nilai)) return false
  const waktu = new Date(`${nilai}T00:00:00Z`)
  return !Number.isNaN(waktu.getTime()) && waktu.toISOString().startsWith(nilai)
}
