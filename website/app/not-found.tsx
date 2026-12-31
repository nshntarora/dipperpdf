import { Header, Footer } from "./site-frame";

export default function NotFound() {
  return (
    <div className="site-shell">
      <Header />
      <main className="missing-page">
        <p className="eyebrow">Error 404</p>
        <h1>Page not found.</h1>
        <p>The page may have moved. Try the toolkit or browse the docs.</p>
        <a className="button" href="/#tools">
          Explore PDF tools
        </a>
        <a href="/docs">Browse docs ↗</a>
      </main>
      <Footer location="not_found_footer" />
    </div>
  );
}
