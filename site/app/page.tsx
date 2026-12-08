import { InstallCommand } from "./install-command";
import { Version } from "./version";

export default function Home() {
  return (
    <main>
      <header className="brand">
        <img src="/icon.png" alt="" width={96} height={96} />
        <div>
          <h1>Tide</h1>
          <Version />
        </div>
      </header>
      <p>A focus timer with music controls for macOS 15 or later.</p>
      <a className="download" href="https://github.com/GithubAnant/tide/releases/latest/download/Tide.dmg">
        Download for Mac
      </a>

      <section aria-labelledby="install-heading">
        <h2 id="install-heading">Install Tide</h2>
        <ol>
          <li>Open Tide.dmg and drag Tide to Applications.</li>
          <li>
            Open Terminal and run this command.
            <InstallCommand />
            <p>Tide isn’t notarized, so the command clears the macOS quarantine flag for Tide.</p>
          </li>
          <li>Open Tide from Applications. Allow Tide to control your music app when macOS asks.</li>
        </ol>
      </section>
    </main>
  );
}
