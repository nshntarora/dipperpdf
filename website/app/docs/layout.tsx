import { Header, Footer } from "../site-frame";
import { DOCS_PAGES } from "../../config/docs";
import { DocsNavigation } from "../../components/docs/DocsNavigation";
import "./docs.css";

export default function DocsLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <>
      <a className="skip-link" href="#docs-main">
        Skip to content
      </a>
      <div className="site-shell">
        <Header />
        <div className="docs-layout">
          <DocsNavigation
            pages={DOCS_PAGES.map(({ slug, title, section }) => ({
              slug,
              title,
              section,
            }))}
          />
          <main id="docs-main" className="docs-main" tabIndex={-1}>
            {children}
          </main>
        </div>
        <Footer location="docs_footer" />
      </div>
    </>
  );
}
