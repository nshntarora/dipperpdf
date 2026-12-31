"use client";

import { useRef, type ReactNode } from "react";

export function WorkflowCarousel({ children }: { children: ReactNode }) {
  const viewport = useRef<HTMLDivElement>(null);
  function move(step: number) {
    const element = viewport.current;
    const card = element?.firstElementChild;
    if (!element || !card) return;
    const gap = Number.parseFloat(getComputedStyle(element).columnGap) || 0;
    const end = element.scrollWidth - element.clientWidth;
    const target =
      element.scrollLeft + step * (card.getBoundingClientRect().width + gap);
    element.scrollTo({
      left:
        step === 1 && element.scrollLeft >= end - 1
          ? 0
          : step === -1 && element.scrollLeft < 1
            ? end
            : target,
      behavior: window.matchMedia("(prefers-reduced-motion: reduce)").matches
        ? "instant"
        : "smooth",
    });
  }

  return (
    <div
      className="home-workflow-carousel"
      role="region"
      aria-roledescription="carousel"
      aria-labelledby="workflows-title"
    >
      <div className="home-carousel-controls">
        <button
          type="button"
          aria-controls="workflow-cards"
          onClick={() => move(-1)}
          aria-label="Previous tool"
        >
          ←
        </button>
        <button
          type="button"
          aria-controls="workflow-cards"
          onClick={() => move(1)}
          aria-label="Next tool"
        >
          →
        </button>
      </div>
      <div
        className="home-workflows"
        id="workflow-cards"
        ref={viewport}
        tabIndex={0}
        aria-label="All PDF tools. Scroll to explore."
        onKeyDown={(event) => {
          if (event.target !== event.currentTarget) return;
          if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
            event.preventDefault();
            move(event.key === "ArrowLeft" ? -1 : 1);
          }
        }}
      >
        {children}
      </div>
    </div>
  );
}
