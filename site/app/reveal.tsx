"use client";

import Lenis from "lenis";
import { useEffect } from "react";

/**
 * Scroll reveals. Nothing is hidden without this script: it only arms elements
 * that start below the fold, then lets CSS spring them in when they're met.
 */
export function Reveal() {
  useEffect(() => {
    if (matchMedia("(prefers-reduced-motion: reduce)").matches || !("IntersectionObserver" in window)) return;
    const items = [...document.querySelectorAll<HTMLElement>("[data-reveal]")].filter(
      (el) => el.getBoundingClientRect().top > innerHeight * 0.9,
    );
    const io = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue;
          entry.target.classList.remove("armed");
          io.unobserve(entry.target);
        }
      },
      { rootMargin: "0px 0px -12% 0px" },
    );
    for (const el of items) {
      el.classList.add("armed");
      io.observe(el);
    }
    return () => io.disconnect();
  }, []);
  return null;
}

/** Gentle smooth scrolling for wheel and anchor links; off for reduced motion and on touch, where native scroll feels right. */
export function SmoothScroll() {
  useEffect(() => {
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const lenis = new Lenis({ lerp: 0.12, wheelMultiplier: 0.9, anchors: { offset: -16 }, autoRaf: true });
    return () => lenis.destroy();
  }, []);
  return null;
}
