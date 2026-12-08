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
          {message === "copied" ? "Copied" : "Copy"}
        </button>
      </div>
      <span className="copy-status" role="status">
        {message === "failed" ? "Select and copy the command manually." : message === "copied" ? "Command copied." : ""}
      </span>
    </>
  );
}
