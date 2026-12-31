import { Header, Footer } from "./site-frame";
import type { Metadata } from "next";
import type { ReactNode } from "react";
import { siteUrl } from "./site-url";

export const legalContactEmail = "support@arterylabs.com";

export function legalMetadata(
  title: string,
  description: string,
  path: "/terms" | "/privacy" | "/cookies",
): Metadata {
  return {
    title,
    description,
    alternates: { canonical: path },
    openGraph: {
      type: "article",
      title,
      description,
      url: path,
      siteName: "DipperPDF",
    },
  };
}

export function LegalPage({
  title,
  children,
}: {
  title: string;
  children: ReactNode;
}) {
  return (
    <div className="site-shell legal-shell">
      <Header />
      <main className="legal-page">
        <article>
          <p className="eyebrow">DIPPERPDF LEGAL</p>
          <h1>{title}</h1>
          <p className="legal-meta">
            Last updated: October 10, 2026 &nbsp;·&nbsp; Artery Ventures, LLP
          </p>
          <div className="legal-content">{children}</div>
        </article>
      </main>
      <Footer location="legal_footer" />
    </div>
  );
}

export function ContactDetails() {
  return (
    <address className="legal-contact">
      <strong>Artery Ventures, LLP</strong>
      <br />
      FO-02, 4th Floor, 28/A, 80 Feet Rd
      <br />
      Indiranagar, Bengaluru, Karnataka 560038
      <br />
      India
      <br />
      <br />
      Email: <a href={`mailto:${legalContactEmail}`}>{legalContactEmail}</a>
      <br />
      Website: <a href={siteUrl}>{siteUrl}</a>
    </address>
  );
}
