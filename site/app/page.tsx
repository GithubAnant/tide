import type { CSSProperties, ReactNode } from "react";
import { InstallCommand } from "./install-command";
import { Logo } from "./logos";
import { Version } from "./version";

const DMG = "https://github.com/GithubAnant/tide/releases/latest/download/Tide.dmg";
const REPO = "https://github.com/GithubAnant/tide";

const delay = (i: number) => ({ "--d": i }) as CSSProperties;

function Arrow() {
  return (
    <svg className="i" viewBox="0 0 16 16" aria-hidden="true">
      <path
        fill="currentColor"
        d="M1.25 8a.75.75 0 0 1 .75-.75h10.19L9.47 4.53a.75.75 0 0 1 1.06-1.06l4 4a.75.75 0 0 1 0 1.06l-4 4a.75.75 0 1 1-1.06-1.06l2.72-2.72H2A.75.75 0 0 1 1.25 8"
      />
    </svg>
  );
}

function DownloadIcon() {
  return (
    <svg className="i" viewBox="0 0 16 16" aria-hidden="true">
      <path
        fill="currentColor"
        d="M8 1.25a.75.75 0 0 1 .75.75v7.19l2.22-2.22a.75.75 0 1 1 1.06 1.06l-3.5 3.5a.75.75 0 0 1-1.06 0l-3.5-3.5a.75.75 0 0 1 1.06-1.06l2.22 2.22V2A.75.75 0 0 1 8 1.25M2.75 13a.75.75 0 0 0 0 1.5h10.5a.75.75 0 0 0 0-1.5z"
      />
    </svg>
  );
}

function Plus() {
  return (
    <svg className="i" viewBox="0 0 16 16" aria-hidden="true">
      <path fill="currentColor" d="M8.75 2.75a.75.75 0 0 0-1.5 0v4.5h-4.5a.75.75 0 0 0 0 1.5h4.5v4.5a.75.75 0 0 0 1.5 0v-4.5h4.5a.75.75 0 0 0 0-1.5h-4.5z" />
    </svg>
  );
}

/** Simple glyphs for the four modes, tinted with each mode's colour from the app. */
const modeIcons: Record<string, ReactNode> = {
  focus: (
    <>
      <circle cx="12" cy="12" r="8" fill="none" stroke="currentColor" strokeWidth="2.2" />
      <circle cx="12" cy="12" r="3.2" fill="currentColor" />
    </>
  ),
  relax: (
    <>
      <path fill="currentColor" d="M3.5 9h13v4.5A5.5 5.5 0 0 1 11 19H9a5.5 5.5 0 0 1-5.5-5.5zM16.5 10h1.2a2.8 2.8 0 0 1 0 5.6h-1.9l.5-1.9h1.4a.9.9 0 0 0 0-1.8h-1.2z" />
      <path d="M7.5 3.5c1 1 1 2.2 0 3.2M11.5 3.5c1 1 1 2.2 0 3.2" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
    </>
  ),
  sleep: <path fill="currentColor" d="M14.5 3.2a8.5 8.5 0 1 0 6.3 11.9A7 7 0 0 1 14.5 3.2" />,
  meditate: (
    <>
      <circle cx="12" cy="5.5" r="2.3" fill="currentColor" />
      <path fill="currentColor" d="M12 9c-2.6 0-4 1.6-4.6 3.8L6 17.5h3.4l.9-3.6.7 3.6h2l.7-3.6.9 3.6H18l-1.4-4.7C16 10.6 14.6 9 12 9" />
      <path fill="currentColor" d="M4 19h16a1 1 0 0 1 0 2H4a1 1 0 0 1 0-2" />
    </>
  ),
};

const modes = [
  { id: "focus", name: "focus", text: "25-minute pomodoros with short breaks and a long one every fourth round. deep work, creativity, learning, light work or motivation." },
  { id: "relax", name: "relax", text: "a 15-minute reset between sessions. recharge, destress, chill or unwind." },
  { id: "sleep", name: "sleep", text: "30 minutes to wind down, sleep deep or take a power nap. the music fades out at the end." },
  { id: "meditate", name: "meditate", text: "10 minutes of quiet, guided or unguided." },
];

const tiles = [
  { img: "/hero-ui.webp", w: 1200, h: 900, title: "a timer you can see", text: "a ring counts down the session, with the time it ends and +2, +5 and +10 minute buttons when you need a little longer.", alt: "Tide's notch panel in Focus mode showing 16:46 left in a Deep Work session, with a pause button and a playing track below." },
  { img: "/notch-music.webp", w: 1160, h: 870, title: "your music, right there", text: "play, pause, skip, seek, shuffle and set the volume in Spotify, Apple Music or YouTube Music without leaving what you're doing.", alt: "Tide's music player in the notch showing album art, a progress bar and playback controls." },
  { img: "/edge-focus.webp", w: 1200, h: 900, title: "a mix for every mode", text: "each mode starts its own playlist when the timer starts. breaks pause it. swap in your own playlists in settings.", alt: "Tide's panel on the right screen edge showing the Focus timer and the current track." },
  { img: "/edge-rail.webp", w: 1180, h: 885, title: "glance at the rail", text: "hover the edge for rings: your timer, your pomodoro cycle and the track. hover a ring for its card.", alt: "Tide's slim rail on the right screen edge, with a card showing Focus round 2 of 4 and the next short break." },
];

const faqs: [string, ReactNode][] = [
  ["is tide really free?", <>yes. tide is free and open source. the code is on <a href={REPO}>GitHub</a>, and every release is built from it.</>],
  ["which Macs does it run on?", <>any Mac on macOS 15 or later. on a Mac without a notch, keep tide on the screen edge or in the menu bar.</>],
  ["why do I need the Terminal command?", <>tide isn&rsquo;t notarized by Apple, so macOS quarantines it after download. the command clears that flag for tide only.</>],
  ["macOS still won't open it.", <>open System Settings → Privacy &amp; Security, scroll down, and click Open Anyway next to the message about tide. then open tide again.</>],
  ["where's the Dock icon?", <>tide has no Dock icon. it lives in the notch: hover over the notch to open it. you can move it to the screen edge or the menu bar.</>],
  ["which music apps work?", <>Spotify, Apple Music and YouTube Music. allow tide to control your music app when macOS asks.</>],
];

export default function Home() {
  return (
    <>
      <a className="skip" href="#main">
        skip to the page
      </a>
      <header className="bar">
        <a className="brand" href="/">
          <img src="/icon.png" alt="" width={28} height={28} />
          tide
        </a>
        <nav aria-label="main">
          <a className="hide-sm" href="#modes">modes</a>
          <a className="hide-sm" href="#install">install</a>
          <a className="hide-sm" href="#faq">questions</a>
          <a className="hide-sm" href={REPO}>github</a>
          <a className="cta" href={DMG}>download</a>
          <details className="menu">
            <summary aria-label="menu">
              <span className="burger" aria-hidden="true"><i /><i /><i /></span>
            </summary>
            <div className="menu-sheet">
              <a href="#modes">modes</a>
              <a href="#install">install</a>
              <a href="#faq">questions</a>
              <a href={REPO}>github</a>
            </div>
          </details>
        </nav>
      </header>

      <main id="main">
        <section className="hero">
          <a className="tag" href="#where">
            <span className="tag-on">lives in your</span>
            <b>notch</b>
            <i aria-hidden="true" />
            <b>screen edge</b>
            <i aria-hidden="true" />
            <b>menu bar</b>
          </a>
          <h1>
            meet <img className="h1-icon" src="/icon.png" alt="" width={96} height={96} /> tide
          </h1>
          <p className="lede">
            a pomodoro focus timer for your Mac that plays your music from <span className="m"><Logo app="spotify" />Spotify</span>,{" "}
            <span className="m"><Logo app="apple" />Apple Music</span> or <span className="m"><Logo app="youtube" />YouTube Music</span>. four modes, one
            timer, right where you look.
          </p>
          <p className="actions">
            <a className="btn primary" href={DMG}>
              <DownloadIcon />
              download for Mac
            </a>
            <a className="btn" href={REPO}>
              star on github
            </a>
          </p>
          <p className="hint">
            free and open source. needs macOS 15 or later. <Version />
          </p>
        </section>

        <section className="stage" aria-label="Tide on a Mac" data-reveal>
          <figure className="stage-frame">
            <img
              src="/hero.webp"
              width={2400}
              height={1500}
              alt="A Mac desktop with an ocean wallpaper. Tide's panel hangs from the notch, showing a Focus timer at 16:46 and the playing track."
            />
            <figcaption className="stage-tag">focus mode, in the notch</figcaption>
          </figure>
        </section>

        <section className="wrap say" data-reveal>
          <h2 className="vh">what tide is</h2>
          <p className="statement">
            start a session <img className="stk" src="/icon.png" alt="" width={56} height={56} /> and tide counts you down in the
            notch, <span className="stk timer" aria-hidden="true"><i />25:00</span> plays the right music and
            tells you when to <em>rest</em>.
          </p>
        </section>

        <section className="wrap modes" id="modes">
          <div className="modes-art" data-reveal>
            <img src="/ocean.webp" alt="" width={1586} height={992} loading="lazy" />
            <div className="modes-card">
              <h2>four modes, one timer.</h2>
              <p className="sub">pick what you&rsquo;re doing. tide sets the length and starts the music.</p>
              <ul className="mode-rows">
                {modes.map((mode, i) => (
                  <li key={mode.id} className={`mode-${mode.id}`} data-reveal style={delay(i)}>
                    <svg viewBox="0 0 24 24" aria-hidden="true">{modeIcons[mode.id]}</svg>
                    <div>
                      <b>{mode.name}</b>
                      <span>{mode.text}</span>
                    </div>
                  </li>
                ))}
              </ul>
            </div>
          </div>
        </section>

        <section className="wrap many">
          <div className="head split" data-reveal>
            <h2>your timer and your music, together.</h2>
            <p>tide keeps the session and the song in one place, so you never switch apps to skip a track or check the time.</p>
          </div>
          <div className="tiles">
            {tiles.map((tile, i) => (
              <article className="tile" key={tile.title} data-reveal style={delay(i % 2)}>
                <h3>{tile.title}</h3>
                <p>{tile.text}</p>
                <div className="tile-art">
                  <img src={tile.img} alt={tile.alt} width={tile.w} height={tile.h} loading="lazy" />
                </div>
              </article>
            ))}
          </div>
        </section>

        <section className="wrap where" id="where">
          <div className="head" data-reveal>
            <h2>lives where you look.</h2>
          </div>
          <div className="ways">
            <article className="way" data-reveal style={delay(0)}>
              <div className="way-art">
                <img src="/notch-square.webp" alt="Tide open in the notch, playing a track." width={1000} height={1000} loading="lazy" />
              </div>
              <h3>in the notch</h3>
              <p>hover over the notch and tide drops down. no Dock icon, no window to lose.</p>
              <a className="go" href={DMG}>download tide <Arrow /></a>
            </article>
            <article className="way" data-reveal style={delay(1)}>
              <div className="way-art">
                <img src="/edge-sleep.webp" alt="Tide on the right screen edge in Sleep mode, with a 30-minute Wind Down session." width={1200} height={900} loading="lazy" />
              </div>
              <h3>on the screen edge</h3>
              <p>a thin pill on the side of your screen. drag it along the edge to where you like it.</p>
              <a className="go" href="#install">see how to install <Arrow /></a>
            </article>
            <article className="way" data-reveal style={delay(2)}>
              <div className="way-art menu-art">
                <img src="/ridge.webp" alt="" width={1586} height={992} loading="lazy" />
                <div className="menubar" aria-hidden="true">
                  <span className="mb-dots"><i /><i /><i /></span>
                  <span className="mb-tide"><img src="/icon.png" alt="" width={18} height={18} />24:13</span>
                </div>
              </div>
              <h3>in the menu bar</h3>
              <p>prefer it out of the way? the same panel opens from a menu bar item instead.</p>
              <a className="go" href={REPO}>read the code <Arrow /></a>
            </article>
          </div>
        </section>

        <section className="free" aria-labelledby="free-heading" data-reveal>
          <h2 id="free-heading" className="free-over">
            for everyone, tide is <span className="mega-free">free</span>
          </h2>
          <ul>
            <li>$0, forever</li>
            <li>open source on GitHub</li>
            <li>macOS 15 or later</li>
          </ul>
        </section>

        <section className="wrap how" id="install" aria-labelledby="install-heading">
          <div className="head" data-reveal>
            <h2 id="install-heading">from download to focus in about two minutes.</h2>
          </div>
          <ol className="steps">
            <li className="step s1" data-reveal style={delay(0)}>
              <span className="n">1</span>
              <h3>drag tide to Applications</h3>
              <p>open Tide.dmg and drag Tide into your Applications folder.</p>
              <a className="btn primary small" href={DMG}>
                <DownloadIcon />
                Tide.dmg
              </a>
            </li>
            <li className="step s2" data-reveal style={delay(1)}>
              <span className="n">2</span>
              <h3>clear the quarantine flag</h3>
              <p>open Terminal and run this command.</p>
              <InstallCommand />
              <p className="why">tide isn&rsquo;t notarized, so the command clears the macOS quarantine flag for tide.</p>
            </li>
            <li className="step s3" data-reveal style={delay(2)}>
              <span className="n">3</span>
              <h3>open tide</h3>
              <p>
                open tide from Applications. it has no Dock icon: look for it in the notch and hover over the notch to open it.
                allow tide to control your music app when macOS asks.
              </p>
            </li>
          </ol>
          <p className="blocked" data-reveal>
            <b>still blocked?</b> open System Settings → Privacy &amp; Security, scroll down, click Open Anyway next to the
            message about tide, then open tide again.
          </p>
        </section>

        <section className="wrap faq" id="faq" aria-labelledby="faq-heading">
          <div className="faq-side" data-reveal>
            <h2 id="faq-heading">questions.</h2>
            <p>
              stuck on something else? <a href={`${REPO}/issues`}>open an issue on GitHub</a>.
            </p>
            <img className="faq-icon" src="/icon.png" alt="" width={112} height={112} loading="lazy" />
          </div>
          <div className="faq-list">
            {faqs.map(([q, a], i) => (
              <details key={q} data-reveal style={delay(i)}>
                <summary>
                  {q}
                  <Plus />
                </summary>
                <p>{a}</p>
              </details>
            ))}
          </div>
        </section>

        <section className="end" aria-labelledby="end-heading">
          <img className="end-art" src="/moonrise.webp" alt="" width={1586} height={992} loading="lazy" />
          <div className="end-text" data-reveal>
            <h2 id="end-heading" className="mega">start your first session.</h2>
            <p>it could be running in two minutes. free, on your own Mac.</p>
            <p className="actions">
              <a className="btn primary" href={DMG}>
                <DownloadIcon />
                download for Mac
              </a>
              <a className="btn light" href={REPO}>
                view on github
              </a>
            </p>
          </div>
        </section>
      </main>

      <footer className="foot">
        <div className="foot-in">
          <div className="foot-brand">
            <a className="brand" href="/">
              <img src="/icon.png" alt="" width={28} height={28} />
              tide
            </a>
            <p>a pomodoro focus timer that lives in your notch.</p>
          </div>
          <div>
            <h2>tide</h2>
            <a href={DMG}>download</a>
            <a href="#install">install</a>
            <a href="#modes">modes</a>
            <a href="#faq">questions</a>
          </div>
          <div>
            <h2>open source</h2>
            <a href={REPO}>github</a>
            <a href={`${REPO}/releases`}>releases</a>
            <a href={`${REPO}/issues`}>report an issue</a>
          </div>
        </div>
        <p className="foot-fine">made for macOS 15 and later. free and open source. screenshots show the real app.</p>
      </footer>
    </>
  );
}
