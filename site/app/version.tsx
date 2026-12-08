"use client";

import { useEffect, useState } from "react";

/** The latest release tag, read live so the page never needs a redeploy. */
export function Version() {
  const [version, setVersion] = useState<string | null>(null);

  useEffect(() => {
    fetch("https://api.github.com/repos/GithubAnant/tide/releases/latest")
      .then((response) => (response.ok ? response.json() : null))
      .then((release) => setVersion(release?.tag_name ?? null))
      .catch(() => setVersion(null));
  }, []);

  return <span className="version">{version ? `latest ${version}` : ""}</span>;
}
