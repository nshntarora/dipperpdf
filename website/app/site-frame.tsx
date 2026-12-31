import { DOWNLOAD_URL, REPOSITORY_URL } from "../config/search-pages";
import { DownloadButton } from "./download-button";

function Brand() {
  return (
    <a className="brand" href="/" aria-label="DipperPDF home">
      <img src="/app-icon.png" width="42" height="42" alt="" />
      <span>
        Dipper<span className="brand-pdf">PDF</span>
        <span className="brand-dot">.</span>
      </span>
    </a>
  );
}

export function Header({ home = false }: { home?: boolean }) {
  const base = home ? "" : "/";
  return (
    <header className="site-header">
      <Brand />
      <nav aria-label="Main navigation">
        <a href={base + "#tools"}>Tools</a>
        <a href={base + "#privacy"}>Privacy</a>
        <a href={base + "#faq"}>FAQ</a>
        <a href="/docs">
          Docs <span aria-hidden="true">↗</span>
        </a>
      </nav>
      <DownloadButton
        className="header-cta"
        location="header"
        href={DOWNLOAD_URL}
      >
        Download<span className="desktop"> for Mac</span>
      </DownloadButton>
    </header>
  );
}

export function Footer({ location }: { location: string }) {
  return (
    <footer className="site-footer" data-analytics-navigation={location}>
      <Brand />
      <nav aria-label="Footer navigation">
        <a href="/docs">Docs</a>
        <a href="/guides/offline-pdf-tools-mac">Offline guide</a>
        <a href={REPOSITORY_URL}>GitHub ↗</a>
        <a href="/privacy">Privacy</a>
        <a href="/terms">Terms</a>
        <a href="/cookies">Cookies</a>
      </nav>
      <a href="#top">Back to top ↑</a>
    </footer>
  );
}
