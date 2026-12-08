import type { Metadata } from "next";
import { Geist_Mono, Schibsted_Grotesk } from "next/font/google";
import type { ReactNode } from "react";
import { Reveal, SmoothScroll } from "./reveal";
import "lenis/dist/lenis.css";
import "./styles.css";

const sans = Schibsted_Grotesk({ subsets: ["latin"], variable: "--font-sans", display: "swap" });
const mono = Geist_Mono({ subsets: ["latin"], variable: "--font-mono", display: "swap" });

export const metadata: Metadata = {
  title: "Tide: a focus timer for your Mac's notch",
  description:
    "A free, open source pomodoro timer for macOS that lives in the notch, on the screen edge or in the menu bar, and plays your music.",
  metadataBase: new URL("https://tide-focus.vercel.app"),
  openGraph: { images: "/hero.webp" },
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en" className={`${sans.variable} ${mono.variable}`}>
      <body>
        {children}
        <Reveal />
        <SmoothScroll />
      </body>
    </html>
  );
}
