import type { Metadata } from "next"
import { TidakDitemukan } from "@/components/ui/TidakDitemukan"

export const metadata: Metadata = {
  title: "Halaman Tidak Ditemukan | SIM Inventori RSCM",
}

export default function NotFound() {
  return (
    <main className="flex min-h-screen w-full items-center justify-center bg-surface p-4">
      <TidakDitemukan />
    </main>
  )
}
