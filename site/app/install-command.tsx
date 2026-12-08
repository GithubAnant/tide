"use client";

import { useState } from "react";

const command = "xattr -dr com.apple.quarantine /Applications/Tide.app";

export function InstallCommand() {
  const [message, setMessage] = useState<"idle" | "copied" | "failed">("idle");

  async function copyCommand() {
    try {
      await navigator.clipboard.writeText(command);
      setMessage("copied");
    } catch {
      setMessage("failed");
    }
  }

  return (
    <>
      <div className="command">
        <pre><code>{command}</code></pre>
        <button type="button" onClick={copyCommand} aria-label="Copy install command">
          <svg viewBox="0 0 16 16" aria-hidden="true">
            {message === "copied" ? (
              <path fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" d="m3.5 8.5 3 3 6-7" />
            ) : (
              <>
                <rect x="5.25" y="5.25" width="8" height="8" rx="2" fill="none" stroke="currentColor" strokeWidth="1.4" />
                <path fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" d="M10.75 3.5A1.75 1.75 0 0 0 9 2.75H4.5A1.75 1.75 0 0 0 2.75 4.5V9a1.75 1.75 0 0 0 .75 1.44" />
              </>
            )}
          </svg>
        </button>
      </div>
      <span className={message === "failed" ? "copy-status" : "copy-status vh"} role="status">
        {message === "failed" ? "Select and copy the command manually." : message === "copied" ? "Command copied." : ""}
      </span>
    </>
  );
}
