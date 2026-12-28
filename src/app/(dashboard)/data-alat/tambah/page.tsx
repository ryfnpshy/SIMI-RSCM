import { notFound } from "next/navigation"
import { FormAlat } from "./FormAlat"
import { alatPenuh, daftarAliasAlat, daftarUnit } from "@/lib/data"
import { idValid } from "@/lib/utils"

export default async function TambahAlatPage({
  searchParams,
}: {
  searchParams: Promise<{ id?: string }>
}) {
  const { id } = await searchParams
  if (id && !idValid(id)) notFound()

  const [unit, alat] = await Promise.all([daftarUnit(), id ? alatPenuh(id) : Promise.resolve(null)])
  // tanpa ini, id yang tidak ada membuka form tambah kosong seolah-olah form ubah
  if (id && !alat) notFound()

  const alias = alat ? await daftarAliasAlat(alat.id) : []

  return (
    <FormAlat
      unit={unit}
      alat={alat}
      aliasAwal={alias
        .filter((item) => item.unit)
        .map((item) => ({ unit: (item.unit as { id: string }).id, alias: item.alias }))}
    />
  )
}
