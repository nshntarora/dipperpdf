import { Header, Footer } from "./site-frame";
import type { Metadata } from "next";
import { AppPreview } from "./preview";
import { WorkflowCarousel } from "./workflow-carousel";
import { DownloadButton } from "./download-button";
import { ToolIcon, type IconName } from "./tool-icon";
import {
  DOWNLOAD_URL,
  REPOSITORY_URL,
  TOOL_PAGES,
} from "../config/search-pages";
import { siteUrlBase } from "./site-url";
import "./home.css";

const title = "Sensitive PDFs. Processed entirely on your Mac. | DipperPDF";
const description =
  "Work with sensitive PDFs entirely offline on your Mac. Merge, compress, split, compare, and more. No uploads, accounts, or in-app tracking. Free and open source.";
export const metadata: Metadata = {
  title,
  description,
  alternates: { canonical: "/" },
  openGraph: { title, description, url: "/" },
  twitter: { title, description },
};

const toolGroups: {
  title: string;
  note: string;
  tools: { name: string; description: string; icon: IconName }[];
}[] = [
  {
    title: "Put things in order.",
    note: "01 / ORGANIZE",
    tools: [
      {
        name: "Merge PDFs",
        description: "Bring separate documents together.",
        icon: "merge",
      },
      {
        name: "Split PDF",
        description: "Break a big document into smaller ones.",
        icon: "split",
      },
      {
        name: "Extract pages",
        description: "Take just the pages you need.",
        icon: "extract",
      },
      {
        name: "Remove pages",
        description: "Leave the extra pages behind.",
        icon: "remove",
      },
      {
        name: "Rotate PDF",
        description: "Give sideways pages a fresh perspective.",
        icon: "rotate",
      },
      {
        name: "Reverse pages",
        description: "Start at the other end.",
        icon: "reverse",
      },
    ],
  },
  {
    title: "Get it ready to go.",
    note: "02 / REFINE",
    tools: [
      {
        name: "Compress PDF",
        description: "Make that attachment a little lighter.",
        icon: "compress",
      },
      {
        name: "Crop PDF",
        description: "Trim the visible edges of your pages.",
        icon: "crop",
      },
      {
        name: "Add page numbers",
        description: "Help everyone find the same page.",
        icon: "number",
      },
      {
        name: "Add watermark",
        description: "Make your document’s status clear.",
        icon: "watermark",
      },
      {
        name: "Remove annotations",
        description: "Clear comments and review markup.",
        icon: "annotations",
      },
    ],
  },
  {
    title: "Find what’s inside.",
    note: "03 / ACCESS",
    tools: [
      {
        name: "Extract text",
        description: "Save selectable text for your next task.",
        icon: "text",
      },
      {
        name: "Edit metadata",
        description: "Update the title, author, and details.",
        icon: "metadata",
      },
      {
        name: "Unlock PDF",
        description: "Use your password. Save an unlocked copy.",
        icon: "unlock",
      },
      {
        name: "Repair PDF",
        description: "Rebuild a copy from readable pages.",
        icon: "repair",
      },
      {
        name: "Compare PDF",
        description: "Find added and removed selectable text.",
        icon: "compare",
      },
      {
        name: "Redact PDF",
        description: "Find text and make a redacted image-only copy.",
        icon: "redact",
      },
    ],
  },
];

const workflows: {
  icon: IconName;
  title: string;
  description: string;
  files: string[];
  result: string;
  steps: string;
  href: string;
}[] = [
  {
    icon: "merge",
    title: "One packet. Ready for review.",
    description: "Bring the agreement and its appendices together in one PDF.",
    files: ["Agreement.pdf", "Appendix.pdf"],
    result: "Review packet.pdf",
    steps: "Choose files → Arrange → Merge",
    href: "/docs/merge-pdfs",
  },
  {
    icon: "compress",
    title: "A little lighter. Easier to send.",
    description:
      "Reduce the size of image-heavy PDFs before sharing. Savings depend on the document.",
    files: ["Presentation.pdf"],
    result: "Smaller presentation.pdf",
    steps: "Open → Choose compression → Save",
    href: "/docs/compress-pdf",
  },
  {
    icon: "split",
    title: "Give each part its own file.",
    description:
      "Break a long document into smaller PDFs for the people who need them.",
    files: ["Handbook.pdf"],
    result: "Handbook part 1.pdf",
    steps: "Open → Choose split → Save",
    href: "/docs/split-pdf",
  },
  {
    icon: "extract",
    title: "Share the pages you need.",
    description:
      "Pull the relevant pages from a longer report into a separate PDF.",
    files: ["Annual report.pdf"],
    result: "Selected pages.pdf",
    steps: "Open → Select pages → Extract",
    href: "/docs/extract-pages",
  },
  {
    icon: "remove",
    title: "Leave the extras behind.",
    description:
      "Remove unwanted pages and save a cleaner copy of your document.",
    files: ["Report with blanks.pdf"],
    result: "Clean report.pdf",
    steps: "Open → Select pages → Remove",
    href: "/docs/remove-pages",
  },
  {
    icon: "rotate",
    title: "The right way up.",
    description:
      "Turn sideways or upside-down pages so your document is easier to read.",
    files: ["Sideways scan.pdf"],
    result: "Rotated scan.pdf",
    steps: "Open → Choose rotation → Save",
    href: "/docs/rotate-pdf",
  },
  {
    icon: "reverse",
    title: "Put the last page first.",
    description:
      "Reverse the page order when a scanned document comes out back to front.",
    files: ["Reversed scan.pdf"],
    result: "Reordered scan.pdf",
    steps: "Open → Reverse → Save",
    href: "/docs/reverse-pages",
  },
  {
    icon: "crop",
    title: "A cleaner frame.",
    description:
      "Trim visible page edges to focus on the content you want to present.",
    files: ["Wide margins.pdf"],
    result: "Cropped pages.pdf",
    steps: "Open → Set crop → Save",
    href: "/docs/crop-pdf",
  },
  {
    icon: "number",
    title: "Keep everyone on the same page.",
    description:
      "Add page numbers so colleagues can reference the same place in a document.",
    files: ["Review packet.pdf"],
    result: "Numbered packet.pdf",
    steps: "Open → Set numbering → Save",
    href: "/docs/add-page-numbers",
  },
  {
    icon: "watermark",
    title: "Make its status clear.",
    description:
      "Add a text watermark to label drafts and documents for review.",
    files: ["Proposal.pdf"],
    result: "Marked proposal.pdf",
    steps: "Open → Set watermark → Save",
    href: "/docs/add-watermark",
  },
  {
    icon: "annotations",
    title: "Clear the review markup.",
    description:
      "Remove annotations and comments from a separate copy when your review is complete.",
    files: ["Reviewed draft.pdf"],
    result: "Clean draft.pdf",
    steps: "Open → Remove annotations → Save",
    href: "/docs/remove-annotations",
  },
  {
    icon: "text",
    title: "Take the words with you.",
    description:
      "Save existing selectable text for your notes or your next writing task. Scanned images need OCR elsewhere.",
    files: ["Research paper.pdf"],
    result: "Research notes.txt",
    steps: "Open → Extract text → Save",
    href: "/docs/extract-text",
  },
  {
    icon: "metadata",
    title: "Get the details right.",
    description:
      "Update the title, author, and other metadata before handing off your PDF.",
    files: ["Final report.pdf"],
    result: "Updated report.pdf",
    steps: "Open → Edit details → Save",
    href: "/docs/edit-pdf-metadata",
  },
  {
    icon: "unlock",
    title: "Open once. Save a working copy.",
    description:
      "Use your document’s password to save an unencrypted copy for your next task.",
    files: ["Protected statement.pdf"],
    result: "Unlocked statement.pdf",
    steps: "Open → Enter password → Save",
    href: "/docs/unlock-pdf",
  },
  {
    icon: "repair",
    title: "Give readable pages a fresh start.",
    description:
      "Rebuild a PDF from the pages that can still be read. Recovery depends on the source file.",
    files: ["Damaged document.pdf"],
    result: "Rebuilt document.pdf",
    steps: "Open → Rebuild → Save",
    href: "/docs/repair-pdf",
  },
  {
    icon: "compare",
    title: "Know what changed.",
    description:
      "Compare selectable text in two versions and save a report of added and removed lines.",
    files: ["Original.pdf", "Revised.pdf"],
    result: "Changes report.pdf",
    steps: "Choose versions → Compare → Save report",
    href: "/docs/compare-pdf",
  },
  {
    icon: "redact",
    title: "Keep private details private.",
    description:
      "Find selectable text and save a redacted, image-only copy with those details covered.",
    files: ["Sensitive report.pdf"],
    result: "Redacted report.pdf",
    steps: "Open → Find text → Redact → Save",
    href: "/docs/redact-pdf",
  },
];

const faqs = [
  {
    q: "Does it really work completely offline?",
    a: "Yes. Once installed, every PDF tool runs on your Mac without network access. You need an internet connection to download the app or read this website, but not to process your documents.",
    href: "/docs/privacy-and-data",
    link: "How your data is handled",
  },
  {
    q: "Where do my documents go?",
    a: "You open files from your Mac and choose where to save the results. DipperPDF does not upload your PDFs or use external PDF services. If you save into an iCloud or other synchronized folder, that service may upload the saved file according to its own settings.",
    href: "/docs/privacy-and-data",
    link: "Read about local processing",
  },
  {
    q: "Is every tool free?",
    a: "Yes. Every tool is included, with no trial, subscription, or paid upgrade. You do not need an account or payment details. The source code is available on GitHub.",
    href: REPOSITORY_URL,
    link: "Explore the source code",
  },
  {
    q: "Will my original PDF change?",
    a: "No. DipperPDF prepares a separate result and prevents saving over an imported source. Review the output, then save it with a fresh filename. To use another tool, import the copy you just saved.",
    href: "/docs/getting-started",
    link: "See the open-to-save workflow",
  },
  {
    q: "Can I work with password-protected PDFs?",
    a: "Use Unlock PDF first with the password and permissions needed for the document. Other tools require an unencrypted input. Unlocking happens locally and saves a separate, unencrypted copy; it does not crack passwords.",
    href: "/docs/unlock-pdf",
    link: "Learn about password-protected files",
  },
  {
    q: "Can it read scanned text?",
    a: "DipperPDF does not include OCR. Text extraction, comparison, and redaction work with existing selectable text, not words inside scanned images. Compression can reduce image-heavy PDFs, but savings depend on the document.",
    href: "/docs/faq",
    link: "More answers in the documentation",
  },
  {
    q: "Does it work on my Mac?",
    a: "DipperPDF is a native Mac app with support for Apple silicon and Intel. Visit the installation guide for system requirements and step-by-step setup instructions.",
    href: "/docs/install",
    link: "View installation requirements",
  },
];

export default function Home() {
  const structuredData = {
    "@context": "https://schema.org",
    "@graph": [
      { "@type": "WebSite", name: "DipperPDF", url: siteUrlBase.href },
      {
        "@type": "Organization",
        name: "DipperPDF",
        url: siteUrlBase.href,
        logo: new URL("/app-icon.png", siteUrlBase).href,
        sameAs: [REPOSITORY_URL],
      },
      {
        "@type": "SoftwareApplication",
        name: "DipperPDF",
        url: siteUrlBase.href,
        operatingSystem: "macOS",
        applicationCategory: "UtilitiesApplication",
        downloadUrl: DOWNLOAD_URL,
        isAccessibleForFree: true,
        offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
      },
    ],
  };
  return (
    <>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: JSON.stringify(structuredData).replace(/</g, "\\u003c"),
        }}
      />
      <a className="skip-link" href="#main">
        Skip to content
      </a>
      <div className="site-shell home" id="top">
        <Header home />
        <main id="main" tabIndex={-1}>
          <section className="hero" aria-labelledby="hero-title">
            <div className="hero-copy">
              <a className="badge" href={REPOSITORY_URL}>
                <i /> Free &amp; open source <span aria-hidden="true">›</span>
              </a>
              <h1 id="hero-title">
                Private PDF tools
                <br />
                <em>for your Mac.</em>
              </h1>
              <p>
                Merge, split, compress, and more. All {TOOL_PAGES.length} tools
                run
                <br className="desktop" /> entirely on your Mac. No uploads, no
                accounts.
              </p>
              <div className="actions">
                <DownloadButton
                  className="button"
                  href={DOWNLOAD_URL}
                  location="hero"
                >
                  Download for Mac
                </DownloadButton>
                <a className="button secondary" href={REPOSITORY_URL}>
                  <svg
                    viewBox="0 0 24 24"
                    fill="currentColor"
                    aria-hidden="true"
                  >
                    <path d="M12 .7a11.6 11.6 0 0 0-3.67 22.6c.58.1.8-.25.8-.56v-2.16c-3.24.7-3.93-1.37-3.93-1.37-.53-1.34-1.29-1.7-1.29-1.7-1.05-.72.08-.71.08-.71 1.17.08 1.78 1.2 1.78 1.2 1.04 1.78 2.73 1.27 3.4.97.1-.75.4-1.26.74-1.55-2.58-.3-5.3-1.3-5.3-5.76 0-1.27.46-2.31 1.2-3.13-.12-.3-.52-1.48.12-3.09 0 0 .98-.31 3.2 1.2a11 11 0 0 1 5.83 0c2.22-1.51 3.2-1.2 3.2-1.2.64 1.61.24 2.79.12 3.09.75.82 1.2 1.86 1.2 3.13 0 4.48-2.72 5.46-5.32 5.75.42.36.79 1.07.79 2.16v3.17c0 .31.21.67.8.56A11.6 11.6 0 0 0 12 .7Z" />
                  </svg>
                  View on GitHub
                </a>
              </div>
            </div>
            <AppPreview />
          </section>
          <section className="chapter" id="tools">
            <p className="eyebrow">The toolkit</p>
            <h2>
              {TOOL_PAGES.length} tools. <em>Zero uploads.</em>
            </h2>
            <div className="home-tool-groups">
              {toolGroups.map((group) => (
                <div className="home-tool-group" key={group.title}>
                  <p className="home-kicker">{group.note}</p>
                  <h3>{group.title}</h3>
                  <ul>
                    {group.tools.map((tool) => (
                      <li key={tool.name}>
                        <a
                          href={`/tools/${TOOL_PAGES.find((page) => page.id === tool.icon)!.slug}`}
                        >
                          <ToolIcon name={tool.icon} />
                          <span>
                            <strong>{tool.name}</strong>
                            <span>{tool.description}</span>
                          </span>
                          <span className="home-tool-arrow" aria-hidden="true">
                            ↗
                          </span>
                        </a>
                      </li>
                    ))}
                  </ul>
                </div>
              ))}
            </div>
          </section>

          <section className="chapter" id="workflows">
            <p className="eyebrow">Workflows</p>
            <h2 id="workflows-title">
              From file to <em>finished.</em>
            </h2>
            <WorkflowCarousel>
              {workflows.map((workflow, index) => (
                <article className="home-workflow" key={workflow.title}>
                  <div
                    className={`home-workflow-art home-workflow-art-${index % 3}`}
                    aria-hidden="true"
                  >
                    <div className="home-file-stack">
                      {workflow.files.map((file) => (
                        <div className="home-mini-file" key={file}>
                          <ToolIcon name="text" />
                          <span>{file}</span>
                          <i />
                          <i />
                          <i />
                        </div>
                      ))}
                    </div>
                    <span className="home-file-arrow">↓</span>
                    <div className="home-result-file">
                      <ToolIcon name={workflow.icon} />
                      <span>{workflow.result}</span>
                      <span>✓</span>
                    </div>
                  </div>
                  <div className="home-workflow-copy">
                    <p className="home-kicker">
                      {
                        TOOL_PAGES.find((tool) => tool.id === workflow.icon)
                          ?.name
                      }
                    </p>
                    <h3>{workflow.title}</h3>
                    <p>{workflow.description}</p>
                    <div className="home-workflow-steps">{workflow.steps}</div>
                    <a className="home-text-link" href={workflow.href}>
                      Learn more <span aria-hidden="true">↗</span>
                    </a>
                  </div>
                </article>
              ))}
            </WorkflowCarousel>

            <a className="home-text-link" href="/docs/getting-started">
              Walk through your first PDF ↗
            </a>
          </section>
          <section id="privacy" className="chapter split">
            <div>
              <p className="eyebrow">Privacy</p>
              <h2>
                Your files stay
                <br />
                <em>on your Mac.</em>
              </h2>
              <a
                className="home-text-link"
                href="/guides/edit-pdf-without-uploading"
              >
                Read the offline guide ↗
              </a>
            </div>
            <div className="home-privacy-points">
              <article>
                <span>01 /</span>
                <div>
                  <h3>Every tool works offline.</h3>
                  <p>
                    Every PDF operation runs locally. Once installed, the app
                    needs no internet connection, account, or external
                    processing service.
                  </p>
                </div>
              </article>
              <article>
                <span>02 /</span>
                <div>
                  <h3>Your original stays yours.</h3>
                  <p>
                    Prepare and review a result before saving a separate copy.
                    You choose its name and destination; your imported source
                    stays unchanged.
                  </p>
                </div>
              </article>
              <article>
                <span>03 /</span>
                <div>
                  <h3>Open source and free of tracking.</h3>
                  <p>
                    No in-app analytics or tracking. Open source, so you can
                    inspect how the app handles your documents.
                  </p>
                  <a className="home-text-link" href={REPOSITORY_URL}>
                    Read the source on GitHub <span aria-hidden="true">↗</span>
                  </a>
                </div>
              </article>
              <p className="home-privacy-footnote">
                You control where results are saved. Cloud-synchronized folders
                follow your storage provider’s settings.{" "}
                <a href="/docs/privacy-and-data">More about privacy & data ↗</a>
              </p>
            </div>
          </section>

          <section id="faq" className="chapter split">
            <div>
              <p className="eyebrow">FAQ</p>
              <h2>
                Common <em>questions.</em>
              </h2>
              <a className="home-text-link" href="/docs">
                Browse the docs ↗
              </a>
            </div>
            <div className="home-faq-list">
              {faqs.map((faq) => (
                <details key={faq.q}>
                  <summary>
                    {faq.q}
                    <span aria-hidden="true">+</span>
                  </summary>
                  <div>
                    <p>{faq.a}</p>
                    <a className="home-text-link" href={faq.href}>
                      {faq.link} ↗
                    </a>
                  </div>
                </details>
              ))}
            </div>
          </section>

          <section id="pricing" className="closing">
            <div id="get-app">
              <img src="/app-icon.png" width="96" height="96" alt="" />
              <h2>
                Your PDF toolkit <em>for Mac.</em>
              </h2>
              <p>
                Free for Apple silicon and Intel Macs running macOS 14 or later.
              </p>
              <DownloadButton
                className="button"
                href={DOWNLOAD_URL}
                location="get_app"
              >
                Download for Mac
              </DownloadButton>
              <a
                className="home-text-link"
                href="/docs/install"
                data-analytics-cta="installation_guide"
                data-analytics-location="get_app"
              >
                Installation guide ↗
              </a>
            </div>
          </section>
        </main>
        <Footer location="home_footer" />
      </div>
    </>
  );
}
