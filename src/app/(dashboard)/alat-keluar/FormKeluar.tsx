"use client"

import { useActionState, useState } from "react"
import { catatDistribusi } from "@/lib/actions/inventori"
import { useAksiSelesai } from "@/components/ui/aksiKlien"
import { tanggalSingkat } from "@/lib/utils"
import type { BarisStok, RingkasAlat } from "@/lib/data"

type UnitRingkas = { id: string; kode: string; nama: string; tipe: string }

export function FormKeluar({ alat, unit, baris }: { alat: RingkasAlat[]; unit: UnitRingkas[]; baris: BarisStok[] }) {
  const [state, formAction, pending] = useActionState(catatDistribusi, undefined)
  useAksiSelesai(state)
  const tujuan = unit.filter((item) => item.tipe !== "gudang")
  const [alatId, setAlatId] = useState("")
  const dipilih = alat.find((item) => item.id === alatId)
  // Sumber distribusi: gudang (default, UC-07) atau CSSD (penyimpanan steril).
  const sumber = unit
    .filter((item) => item.tipe === "gudang" || item.tipe === "cssd")
    .sort((a, b) => (a.tipe === "gudang" ? -1 : b.tipe === "gudang" ? 1 : 0))
  const stokSumber = (tipe: string) =>
    tipe === "gudang" ? (dipilih?.stok_gudang ?? 0) : (dipilih?.stok_cssd ?? 0)

  const [asalId, setAsalId] = useState(sumber[0]?.id ?? "")
  const [tujuanId, setTujuanId] = useState("")
  const kedaluwarsaDi = (kodeUnik?: string, kodeUnit?: string) =>
    baris.find((b) => b.kedaluwarsa && b.alat?.kode_unik === kodeUnik && b.unit?.kode === kodeUnit)
  const labelKedaluwarsa = (kodeUnik: string) => {
    const lokasi = sumber.filter((item) => kedaluwarsaDi(kodeUnik, item.kode)).map((item) => item.kode)
    return lokasi.length ? ` — KEDALUWARSA di ${lokasi.join(", ")}` : ""
  }
  const stokKedaluwarsa = kedaluwarsaDi(dipilih?.kode_unik, unit.find((item) => item.id === asalId)?.kode)
  // Pengiriman ke CSSD tetap boleh supaya alat bisa disteril ulang; sama dengan trg_keluar_before.
  const ditolak = Boolean(stokKedaluwarsa) && unit.find((item) => item.id === tujuanId)?.tipe !== "cssd"

  return (
    <form
      className="flex flex-col gap-4"
      action={formAction}
      // React mengosongkan form setelah action selesai; samakan state dengan pilihan yang tampil.
      onReset={() => {
        setAlatId("")
        setAsalId(sumber[0]?.id ?? "")
        setTujuanId("")
      }}
    >
      <div className="flex flex-col gap-1.5">
        <label className="font-label-lg text-label-lg text-on-surface" htmlFor="alat_id">
          Alat <span className="text-error">*</span>
        </label>
        <select
          className="w-full appearance-none rounded-lg bg-surface-container-low px-3 py-2.5 font-body-md text-body-md text-on-surface shadow-xs ring-1 ring-inset ring-outline-variant/50 focus:bg-surface-container-lowest focus:outline-none focus:ring-2 focus:ring-primary"
          id="alat_id"
          name="alat_id"
          required
          defaultValue=""
          onChange={(e) => setAlatId(e.target.value)}
        >
          <option disabled value="">
            Pilih alat berdasarkan kode unik...
          </option>
          {alat.map((item) => (
            <option key={item.id} value={item.id}>
              {item.kode_unik} — {item.nama} (gudang: {item.stok_gudang}, CSSD: {item.stok_cssd} {item.satuan})
              {labelKedaluwarsa(item.kode_unik)}
            </option>
          ))}
        </select>
      </div>

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <div className="flex flex-col gap-1.5">
          <label className="font-label-lg text-label-lg text-on-surface" htmlFor="unit_asal">
            Sumber <span className="text-error">*</span>
          </label>
          <select
            className="w-full appearance-none rounded-lg bg-surface-container-low px-3 py-2.5 font-body-md text-body-md text-on-surface shadow-xs ring-1 ring-inset ring-outline-variant/50 focus:bg-surface-container-lowest focus:outline-none focus:ring-2 focus:ring-primary"
            id="unit_asal"
            name="unit_asal"
            required
            defaultValue={sumber[0]?.id ?? ""}
            onChange={(e) => setAsalId(e.target.value)}
          >
            {sumber.map((item) => (
              <option key={item.id} value={item.id}>
                {item.nama} ({item.kode}) — {stokSumber(item.tipe)} {dipilih?.satuan ?? "unit"}
                {kedaluwarsaDi(dipilih?.kode_unik, item.kode) ? " — KEDALUWARSA" : ""}
              </option>
            ))}
          </select>
          <p className="font-body-sm text-body-sm text-on-surface-variant">
            Gudang menyimpan stok umum; CSSD menyimpan instrumen steril siap pakai.
          </p>
        </div>
        <div className="flex flex-col gap-1.5">
          <label className="font-label-lg text-label-lg text-on-surface" htmlFor="unit_tujuan">
            Unit Tujuan <span className="text-error">*</span>
          </label>
          <select
            className="w-full appearance-none rounded-lg bg-surface-container-low px-3 py-2.5 font-body-md text-body-md text-on-surface shadow-xs ring-1 ring-inset ring-outline-variant/50 focus:bg-surface-container-lowest focus:outline-none focus:ring-2 focus:ring-primary"
            id="unit_tujuan"
            name="unit_tujuan"
            required
            defaultValue=""
            onChange={(e) => setTujuanId(e.target.value)}
          >
            <option disabled value="">
              Pilih unit penerima...
            </option>
            {tujuan.map((item) => (
              <option key={item.id} value={item.id}>
                {item.nama} ({item.kode})
              </option>
            ))}
          </select>
        </div>
        <div className="flex flex-col gap-1.5">
          <label className="font-label-lg text-label-lg text-on-surface" htmlFor="jumlah">
            Jumlah Dikirim <span className="text-error">*</span>
          </label>
          <input
            className="w-full rounded-lg bg-surface-container-low px-3 py-2.5 font-label-code text-label-lg text-on-surface shadow-xs ring-1 ring-inset ring-outline-variant/50 focus:bg-surface-container-lowest focus:outline-none focus:ring-2 focus:ring-primary"
            defaultValue={1}
            id="jumlah"
            min={1}
            name="jumlah"
            required
            type="number"
          />
          <p className="font-body-sm text-body-sm text-on-surface-variant">Stok sumber berkurang saat transaksi dibuat.</p>
        </div>
        <div className="flex flex-col gap-1.5">
          <label className="font-label-lg text-label-lg text-on-surface" htmlFor="tanggal">
            Tanggal Distribusi
          </label>
          <input
            className="w-full rounded-lg bg-surface-container-low px-3 py-2.5 font-body-md text-body-md text-on-surface shadow-xs ring-1 ring-inset ring-outline-variant/50 focus:bg-surface-container-lowest focus:outline-none focus:ring-2 focus:ring-primary"
            id="tanggal"
            name="tanggal"
            type="date"
          />
        </div>
        <div className="flex flex-col gap-1.5">
          <label className="font-label-lg text-label-lg text-on-surface" htmlFor="nomor_bast">
            Nomor BAST / Dokumen
          </label>
          <input
            className="w-full rounded-lg bg-surface-container-low px-3 py-2.5 font-body-md text-body-md text-on-surface shadow-xs ring-1 ring-inset ring-outline-variant/50 focus:bg-surface-container-lowest focus:outline-none focus:ring-2 focus:ring-primary"
            id="nomor_bast"
            name="nomor_bast"
            placeholder="opsional"
          />
        </div>
        <div className="flex flex-col gap-1.5 sm:col-span-2">
          <label className="font-label-lg text-label-lg text-on-surface" htmlFor="catatan">
            Catatan
          </label>
          <input
            className="w-full rounded-lg bg-surface-container-low px-3 py-2.5 font-body-md text-body-md text-on-surface shadow-xs ring-1 ring-inset ring-outline-variant/50 focus:bg-surface-container-lowest focus:outline-none focus:ring-2 focus:ring-primary"
            id="catatan"
            name="catatan"
            placeholder="opsional"
          />
        </div>
      </div>

      {stokKedaluwarsa && (
        <div className="rounded-lg bg-error-container px-4 py-3 font-body-md text-body-md text-on-error-container" role="alert">
          Masa steril alat di {stokKedaluwarsa.unit?.nama} berakhir {tanggalSingkat(stokKedaluwarsa.tanggal_kedaluwarsa)}.
          Alat ini harus disteril ulang lewat batch baru sebelum didistribusikan.
        </div>
      )}

      {state?.error && (
        <div className="rounded-lg bg-error-container px-4 py-3 font-body-md text-body-md text-on-error-container">
          {state.error}
        </div>
      )}

      <div className="flex items-center justify-end gap-2">
        <button
          className="flex items-center gap-2 rounded-lg bg-primary px-6 py-2.5 font-label-lg text-label-lg text-on-primary shadow-primary transition-all duration-150 hover:-translate-y-0.5 hover:shadow-lg active:translate-y-0 hover:bg-primary-container disabled:opacity-70"
          disabled={pending || ditolak}
          type="submit"
        >
          <span className="material-symbols-outlined text-base">local_shipping</span>
          {pending ? "Mengirim..." : "Catat Distribusi"}
        </button>
      </div>
    </form>
  )
}
