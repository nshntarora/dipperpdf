"use client";

import { useState } from "react";
import { ToolIcon } from "./tool-icon";

const modes = [
  ["merge", "Merge PDFs", "Combine multiple PDFs into one document."],
  ["compress", "Compress PDF", "Choose a compression level for your document."],
  ["split", "Split PDF", "Choose where to split your document."],
  ["rotate", "Rotate PDF", "Turn your pages clockwise."],
  ["extract", "Extract Pages", "Select pages to keep in a new PDF."],
  ["remove", "Remove Pages", "Select pages to leave out of your copy."],
] as const;
const pages = ["The Alps", "Field Notes", "Summits"];

export function AppPreview() {
  const [mode, setMode] = useState<(typeof modes)[number]>(modes[0]);
  const [order, setOrder] = useState([0, 1, 2]);
  const [angle, setAngle] = useState(0);
  const [choice, setChoice] = useState(1);
  const [selected, setSelected] = useState<number[]>([0]);
  const [complete, setComplete] = useState(false);
  const [id, title, description] = mode;
  const picking = id === "extract" || id === "remove";
  const choices =
    id === "compress"
      ? ["Light", "Balanced", "Strong"]
      : ["After page 1", "After page 2"];
  const result =
    id === "merge"
      ? "3 files combined"
      : id === "rotate"
        ? "Pages rotated " + (angle % 360) + "°"
        : id === "split"
          ? "2 files created"
          : id === "compress"
            ? choices[choice] + " compression applied"
            : selected.length +
              (selected.length === 1 ? " page " : " pages ") +
              (id === "extract" ? "extracted" : "removed");
  return (
    <figure className="demo" aria-label="Interactive preview with sample PDFs">
      <div className="window">
        <aside>
          <div className="lights" aria-hidden="true">
            <i />
            <i />
            <i />
          </div>
          <strong>PDF Tools</strong>
          <div className="modes">
            {modes.map((item) => (
              <button
                key={item[0]}
                aria-pressed={id === item[0]}
                onClick={() => {
                  setMode(item);
                  setChoice(1);
                  setComplete(false);
                }}
              >
                <ToolIcon name={item[0]} />
                {item[1]}
              </button>
            ))}
          </div>
          <a
            href="#tools"
            data-analytics-cta="explore_tools"
            data-analytics-location="hero"
          >
            All tools ↓
          </a>
        </aside>
        <div className="stage" key={id}>
          <h2>{title}</h2>
          <p>{description}</p>
          <div className={"covers " + (complete ? "finished " + id : "")}>
            {(id === "merge" ? order : [0, 1, 2])
              .filter(
                (page) =>
                  !complete ||
                  !picking ||
                  selected.includes(page) === (id === "extract"),
              )
              .map((page, index) => {
                const cover = (
                  <span className="paper-wrap">
                    <span
                      className={"cover cover-" + page}
                      style={{
                        transform:
                          id === "rotate"
                            ? "rotate(" + angle + "deg)"
                            : undefined,
                      }}
                    >
                      <small>ALPINE JOURNAL</small>
                      {pages[page]}
                    </span>
                  </span>
                );
                const name =
                  id === "merge" ? pages[page] + ".pdf" : "Page " + (page + 1);
                return picking && !complete ? (
                  <button
                    key={page}
                    aria-pressed={selected.includes(page)}
                    onClick={() =>
                      setSelected(
                        selected.includes(page)
                          ? selected.filter((n) => n !== page)
                          : [...selected, page],
                      )
                    }
                  >
                    {cover}
                    {name}
                  </button>
                ) : (
                  <div key={page}>
                    {cover}
                    {complete && id === "split"
                      ? index <= choice
                        ? "Part 1"
                        : "Part 2"
                      : name}
                    {id === "merge" && !complete && (
                      <div className="reorder">
                        {[-1, 1].map((step) => (
                          <button
                            key={step}
                            aria-label={
                              "Move " + name + (step < 0 ? " left" : " right")
                            }
                            disabled={
                              index + step < 0 || index + step >= order.length
                            }
                            onClick={() => {
                              const next = [...order];
                              next.splice(index, 1);
                              next.splice(index + step, 0, page);
                              setOrder(next);
                            }}
                          >
                            {step < 0 ? "←" : "→"}
                          </button>
                        ))}
                      </div>
                    )}
                  </div>
                );
              })}
          </div>
          <div className="controls">
            {complete ? (
              <>
                <span role="status">✓ {result}</span>
                <button
                  onClick={() => {
                    setComplete(false);
                    setOrder([0, 1, 2]);
                    setAngle(0);
                    setChoice(1);
                    setSelected([0]);
                  }}
                >
                  Reset preview
                </button>
              </>
            ) : (
              <>
                {(id === "compress" || id === "split") && (
                  <div>
                    {choices.map((label, i) => (
                      <button
                        key={label}
                        aria-pressed={i === choice}
                        onClick={() => setChoice(i)}
                      >
                        {label}
                      </button>
                    ))}
                  </div>
                )}
                {id === "rotate" && (
                  <button onClick={() => setAngle(angle + 90)}>
                    Rotate 90° ↻
                  </button>
                )}
                <button
                  className="run"
                  disabled={
                    (id === "rotate" && angle % 360 === 0) ||
                    (picking &&
                      (!selected.length ||
                        (id === "remove" && selected.length === 3)))
                  }
                  onClick={() => setComplete(true)}
                >
                  {id === "rotate" ? "Apply" : title}
                </button>
              </>
            )}
          </div>
        </div>
      </div>
      <figcaption>Interactive preview · Sample documents only</figcaption>
    </figure>
  );
}
