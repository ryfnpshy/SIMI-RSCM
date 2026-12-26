"use client"

import { useState } from "react"
import { AksiForm } from "@/components/ui/AksiForm"
import { verifikasiBatch } from "@/lib/actions/sterilisasi"

const KELAS_ISIAN =
  "w-full appearance-none rounded-lg bg-surface-container-low px-3 py-2.5 font-body-md text-body-md text-on-surface shadow-xs ring-1 ring-inset ring-outline-variant/50 focus:bg-surface-container-lowest focus:outline-none focus:ring-2 focus:ring-primary disabled:cursor-not-allowed disabled:opacity-60"

const keNilai = (hasil: boolean | null) => (hasil === null ? "" : String(hasil))

export function FormVerifikasi({
  batchId,
  bowie: bowieAwal,
  biologis: biologisAwal,
  catatan,
  alasanTerkunci,
}: {
  batchId: string
  bowie: boolean | null
  biologis: boolean | null
  catatan: string | null
  /** Terisi = form terkunci, dan teks ini ditampilkan sebagai alasannya. */
  alasanTerkunci: string | null
}) {
  const [bowie, setBowie] = useState(keNilai(bowieAwal))
  const [biologis, setBiologis] = useState(keNilai(biologisAwal))

  const terkunci = alasanTerkunci !== null
  const wajibCatatan = !terkunci && (bowie === "false" || biologis === "false")

  return (
    <AksiForm aksi={verifikasiBatch}>
      {terkunci && (
        <p className="mb-3 flex items-start gap-2 rounded-lg bg-surface-container px-3 py-2 font-body-sm text-body-sm text-on-surface-variant">
          <span className="material-symbols-outlined text-base">lock</span>
          {alasanTerkunci}
        </p>
      )}
      {catatan && (
        <p className="mb-3 font-body-sm text-body-sm text-on-surface-variant">
          Catatan batch saat ini: <span className="text-on-surface">{catatan}</span>
        </p>
      )}
      <fieldset className="flex min-w-0 flex-col gap-3" disabled={terkunci}>
        <input name="batch_id" type="hidden" value={batchId} />
        <label className="flex flex-col gap-1.5">
          <span className="font-label-lg text-label-lg text-on-surface">Indikator Bowie-Dick</span>
          <select className={KELAS_ISIAN} name="bowie" onChange={(e) => setBowie(e.target.value)} required value={bowie}>
            <option disabled value="">
              {terkunci ? "Belum diuji" : "Pilih hasil"}
            </option>
            <option value="true">Lulus</option>
            <option value="false">Tidak Lulus</option>
          </select>
        </label>
        <label className="flex flex-col gap-1.5">
          <span className="font-label-lg text-label-lg text-on-surface">Uji Biologis (Spore Test)</span>
          <select className={KELAS_ISIAN} name="biologis" onChange={(e) => setBiologis(e.target.value)} required value={biologis}>
            <option disabled value="">
              {terkunci ? "Belum diuji" : "Pilih hasil"}
            </option>
            <option value="true">Lulus</option>
            <option value="false">Tidak Lulus</option>
          </select>
        </label>
        {!terkunci && (
          <label className="flex flex-col gap-1.5">
            <span className="font-label-lg text-label-lg text-on-surface">
              Catatan {wajibCatatan && <span className="text-error">*</span>}
            </span>
            <input
              className={KELAS_ISIAN}
              name="catatan"
              pattern={wajibCatatan ? ".*\\S.*" : undefined}
              placeholder={wajibCatatan ? "Jelaskan alasan tidak lulus" : "opsional"}
              required={wajibCatatan}
              title={wajibCatatan ? "Catatan wajib diisi jika salah satu uji tidak lulus" : undefined}
            />
          </label>
        )}
        <button
          className="flex items-center justify-center gap-2 rounded-lg bg-primary px-5 py-2.5 font-label-lg text-label-lg text-on-primary shadow-primary transition-all duration-150 enabled:hover:-translate-y-0.5 enabled:hover:bg-primary-container enabled:hover:shadow-lg enabled:active:translate-y-0 disabled:cursor-not-allowed disabled:opacity-50"
          type="submit"
        >
          <span className="material-symbols-outlined text-base">verified</span>
          Simpan Hasil Verifikasi
        </button>
      </fieldset>
    </AksiForm>
  )
}
