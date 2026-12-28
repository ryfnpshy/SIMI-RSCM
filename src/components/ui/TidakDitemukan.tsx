import Link from "next/link"

/** Isi halaman 404, dipakai di luar maupun di dalam area dashboard. */
export function TidakDitemukan() {
  return (
    <section className="mx-auto w-full max-w-lg rounded-xl bg-surface-container-lowest p-8 text-center shadow-card ring-1 ring-outline-variant/50">
      <span className="material-symbols-outlined text-5xl text-primary" aria-hidden="true">
        search_off
      </span>
      <p className="mt-2 font-label-code text-label-code text-on-surface-variant">404</p>
      <h1 className="mt-1 font-headline-md text-headline-md text-on-surface">Halaman Tidak Ditemukan</h1>
      <p className="mt-2 font-body-md text-body-md text-on-surface-variant">
        Alamat yang dibuka salah, atau datanya sudah tidak tersedia.
      </p>
      <Link
        className="mt-6 inline-flex items-center gap-2 rounded-lg bg-primary px-5 py-2.5 font-label-lg text-label-lg text-on-primary shadow-primary transition-all duration-150 hover:-translate-y-0.5 hover:bg-primary-container hover:shadow-lg active:translate-y-0"
        href="/dashboard"
      >
        <span className="material-symbols-outlined text-base" aria-hidden="true">
          arrow_back
        </span>
        Kembali ke Dashboard
      </Link>
    </section>
  )
}
