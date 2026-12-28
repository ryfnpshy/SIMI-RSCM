import { cn } from "@/lib/utils"

/** Label + warna lencana untuk status alat (kolom `status` di stok_unit/riwayat_status). */
export const LABEL_STATUS: Record<string, string> = {
  tersedia: "Tersedia di Gudang",
  di_unit: "Di Unit Medis",
  dalam_proses_sterilisasi: "Dalam Proses Sterilisasi",
  perlu_resterilisasi: "Perlu Resterilisasi",
  rusak: "Rusak",
  dalam_perbaikan: "Dalam Perbaikan",
}

/**
 * Status transaksi keluar dan akun. Dipisah dari LABEL_STATUS karena map itu juga
 * mengisi pilihan "Status Baru" di FormStatus.
 */
const LABEL_STATUS_LAIN: Record<string, string> = {
  menunggu_konfirmasi: "Menunggu Konfirmasi",
  diterima: "Diterima",
  perlu_tindak_lanjut: "Perlu Tindak Lanjut",
  dibatalkan: "Dibatalkan",
  menunggu_aktivasi: "Menunggu Aktivasi",
  aktif: "Aktif",
  nonaktif: "Nonaktif",
}

const TONE_STATUS: Record<string, string> = {
  tersedia: "bg-primary/10 text-primary",
  di_unit: "bg-secondary-fixed text-secondary",
  dalam_proses_sterilisasi: "bg-secondary-fixed text-secondary",
  perlu_resterilisasi: "bg-tertiary-fixed/60 text-tertiary",
  rusak: "bg-error-container text-on-error-container",
  dalam_perbaikan: "bg-tertiary-fixed/60 text-tertiary",
}

export function labelStatus(status: string | null | undefined) {
  if (!status) return "—"
  return LABEL_STATUS[status] ?? LABEL_STATUS_LAIN[status] ?? status.replace(/_/g, " ")
}

export function StatusBadge({ status, className }: { status: string | null | undefined; className?: string }) {
  const kunci = status ?? ""
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 font-badge-sm text-badge-sm font-semibold ring-1 ring-inset ring-current/15",
        TONE_STATUS[kunci] ?? "bg-surface-container-high text-on-surface-variant",
        className
      )}
    >
      <span className="h-1.5 w-1.5 rounded-full bg-current" />
      {labelStatus(status)}
    </span>
  )
}

export const LABEL_TAHAP: Record<string, string> = {
  penerimaan_kotor: "Penerimaan Kotor",
  pencucian: "Pencucian",
  pengemasan: "Pengemasan",
  sterilisasi: "Sterilisasi",
  pendinginan: "Pendinginan",
  penyimpanan: "Penyimpanan Steril",
  terdistribusi: "Terdistribusi",
  gagal: "Gagal Verifikasi",
}

export const URUTAN_TAHAP = [
  "penerimaan_kotor",
  "pencucian",
  "pengemasan",
  "sterilisasi",
  "pendinginan",
  "penyimpanan",
  "terdistribusi",
] as const

/** Tahap yang boleh diisi hasil uji mutu; sama dengan aturan di `api_verifikasi_batch`. */
export const TAHAP_VERIFIKASI: readonly string[] = ["pendinginan", "penyimpanan"]

export function labelTahap(tahap: string | null | undefined) {
  if (!tahap) return "—"
  return LABEL_TAHAP[tahap] ?? tahap.replace(/_/g, " ")
}

const LABEL_KODE: Record<string, string> = {
  ...LABEL_STATUS,
  ...LABEL_STATUS_LAIN,
  ...LABEL_TAHAP,
  saldo_awal: "Saldo Awal",
}

/** Ganti kode bergaris bawah yang dikenal di dalam kalimat; teks lain dibiarkan. */
export function rapikanKode(teks: string) {
  return teks.replace(/\b[a-z]+(?:_[a-z]+)+\b/g, (kode) => LABEL_KODE[kode] ?? kode)
}
