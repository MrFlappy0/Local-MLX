import { useEffect, useRef, useState } from "react";
import { REPO, store, useLang, useT } from "./Shell.jsx";
import { DEFAULT_ROBOT, LOOKS, Robot } from "./Robot.jsx";
import skills from "./skills.json";

const calm = () => matchMedia("(prefers-reduced-motion: reduce)").matches;

/* ---------- Hero: the robot and a scripted chat ---------- */

const DEMO = [
  [["Plan three days in Kyoto", "Prépare trois jours à Kyoto"],
   ["Day 1: Higashiyama and Kiyomizu-dera. Day 2: Arashiyama early, then Kinkaku-ji. Day 3: Fushimi Inari at sunrise and Gion in the evening.",
    "Jour 1 : Higashiyama et Kiyomizu-dera. Jour 2 : Arashiyama tôt, puis Kinkaku-ji. Jour 3 : Fushimi Inari au lever du soleil et Gion le soir."]],
  [["Explain actors in Swift", "Explique les actors en Swift"],
   ["An actor protects its own state: only one task touches it at a time, and you use await to get in. No locks to manage.",
    "Un actor protège son propre état : une seule tâche y touche à la fois, et on y entre avec await. Aucun verrou à gérer."]],
  [["Make this email kinder", "Rends cet e-mail plus aimable"],
   ["“Thanks for your patience! Could you send the figures by Thursday? That would help me a lot.”",
    "« Merci pour votre patience ! Pourriez-vous envoyer les chiffres d'ici jeudi ? Cela m'aiderait beaucoup. »"]],
];

function Hero({ robot }) {
  const t = useT();
  const lang = useLang() === "fr" ? 1 : 0;
  const [asked, setAsked] = useState(null);
  const [shown, setShown] = useState(0);
  const [thinking, setThinking] = useState(false);
  const [offline, setOffline] = useState(false);
  const answer = asked === null ? "" : DEMO[asked][1][lang];

  useEffect(() => {
    if (asked === null) return undefined;
    setShown(0);
    setThinking(true);
    let timer = setTimeout(function step() {
      setThinking(false);
      setShown((n) => (calm() ? answer.length : n + 2));
      timer = setTimeout(step, 28);
    }, 900);
    return () => clearTimeout(timer);
  }, [asked, lang]);

  const typing = asked !== null && !thinking && shown < answer.length;
  const mood = thinking ? "thinking" : typing ? "speaking" : "idle";

  return (
    <section className="hero">
      <div className="hero-copy">
        <h1>{t("AI that stays on your device.", "Une IA qui reste sur votre appareil.")}</h1>
        <p className="lede">{t("Local MLX runs open models on iPhone, iPad and Mac. Download one, then talk to it, even without a connection.",
          "Local MLX fait tourner des modèles ouverts sur iPhone, iPad et Mac. Téléchargez-en un, puis parlez-lui, même sans connexion.")}</p>
        <div className="actions">
          <a className="btn" href="#get">{t("Get the app", "Obtenir l'application")}</a>
          <a className="btn ghost" href={REPO}>{t("View the source", "Voir le code")}</a>
        </div>
        <p className="muted">{t("Free and open source (MIT). No account.", "Gratuit et open source (MIT). Aucun compte.")}</p>
      </div>

      <div className="console" id="try">
        <div className="console-top">
          <span className={offline ? "net off" : "net"}>{offline ? t("Offline", "Hors ligne") : t("Online", "En ligne")}</span>
          <label className="switch">
            <input type="checkbox" checked={offline} onChange={(e) => setOffline(e.target.checked)} />
            <span>{t("Airplane mode", "Mode avion")}</span>
          </label>
        </div>
        <Robot size={230} mood={mood} robot={robot} />
        <div className="talk" aria-live="polite">
          {asked === null
            ? <p className="muted">{t("Ask me something. Then turn on airplane mode and ask again.", "Demandez-moi quelque chose. Puis activez le mode avion et recommencez.")}</p>
            : <>
                <p className="me">{DEMO[asked][0][lang]}</p>
                <p className="it">{thinking ? <span className="dots"><i /><i /><i /></span> : answer.slice(0, shown)}</p>
              </>}
        </div>
        <div className="chips">
          {DEMO.map(([q], i) => <button type="button" key={q[0]} onClick={() => { setAsked(null); requestAnimationFrame(() => setAsked(i)); }}>{q[lang]}</button>)}
        </div>
        <p className="fine">{t("Scripted demo: no model runs in this page. In the app, a downloaded model writes the answer on your device.",
          "Démo scénarisée : aucun modèle ne tourne dans cette page. Dans l'application, un modèle téléchargé écrit la réponse sur votre appareil.")}</p>
      </div>
    </section>
  );
}

/* ---------- Where your words go ---------- */

function Flow() {
  const t = useT();
  const [local, setLocal] = useState(true);
  return (
    <section className="block reveal">
      <h2>{t("Where do your words go?", "Où vont vos mots ?")}</h2>
      <div className="seg" role="group">
        <button type="button" aria-pressed={!local} onClick={() => setLocal(false)}>{t("A cloud assistant", "Un assistant en ligne")}</button>
        <button type="button" aria-pressed={local} onClick={() => setLocal(true)}>Local MLX</button>
      </div>
      <svg className={local ? "flow local" : "flow"} viewBox="0 0 800 240" role="img"
        aria-label={local ? t("Your message goes to the model on your device and back.", "Votre message va au modèle sur votre appareil et revient.")
          : t("Your message leaves your device for a company's server.", "Votre message quitte votre appareil vers le serveur d'une entreprise.")}>
        <rect x="20" y="30" width="360" height="180" rx="28" className="device" />
        <text x="200" y="65">{t("Your device", "Votre appareil")}</text>
        <rect x="60" y="100" width="110" height="70" rx="16" className="node" /><text x="115" y="141">{t("You", "Vous")}</text>
        <rect x="230" y="100" width="110" height="70" rx="16" className="node model" /><text x="285" y="141">{local ? t("Model", "Modèle") : "App"}</text>
        <rect x="620" y="85" width="160" height="100" rx="20" className="server" /><text x="700" y="141">{t("Server", "Serveur")}</text>
        <path d="M170 122H230" className="wire on" /><path d="M230 148H170" className="wire on back" />
        <path d="M340 122C470 60 520 60 620 115" className="wire out" /><path d="M620 155C520 210 470 210 340 148" className="wire out back" />
      </svg>
      <p className="center">{local
        ? t("Messages and documents are processed on your device. The internet is used to download models, and for the options you turn on.",
            "Messages et documents sont traités sur votre appareil. Internet sert à télécharger les modèles, et aux options que vous activez.")
        : t("With a cloud assistant, each message travels to a server that answers it.",
            "Avec un assistant en ligne, chaque message part vers un serveur qui y répond.")}</p>
    </section>
  );
}

/* ---------- Model picker (mirrors DeviceModelRecommendations.swift) ---------- */

const USES = [["Quick chat", "Discussion"], ["Documents", "Documents"], ["Coding", "Code"], ["Images", "Images"]];
const TIERS = [
  [["iPhone or iPad under 8 GB", "iPhone ou iPad de moins de 8 Go"], [["Qwen3-0.6B-4bit", .4], ["LFM2.5-1.2B-Instruct-4bit", .7], ["Qwen2.5-Coder-1.5B-Instruct-4bit", .9], ["SmolVLM2-500M-Video-Instruct-mlx", 1]]],
  [["iPhone or iPad, 8 GB or more", "iPhone ou iPad, 8 Go ou plus"], [["Llama-3.2-3B-Instruct-4bit", 1.8], ["Qwen3-4B-4bit", 2.3], ["Qwen2.5-Coder-1.5B-Instruct-4bit", .9], ["Qwen2.5-VL-3B-Instruct-4bit", 1.8]]],
  [["Mac under 16 GB", "Mac de moins de 16 Go"], [["Llama-3.2-3B-Instruct-4bit", 1.8], ["Qwen3-4B-4bit", 2.3], ["Qwen2.5-Coder-1.5B-Instruct-4bit", .9], ["gemma-4-e2b-it-4bit", 3.6]]],
  [["Mac with 16 to 31 GB", "Mac de 16 à 31 Go"], [["Qwen3-8B-4bit", 4.6], ["Qwen3-14B-4bit", 7.9], ["Qwen2.5-Coder-7B-Instruct-4bit", 4.3], ["gemma-4-e4b-it-4bit", 5.2]]],
  [["Mac with 32 GB or more", "Mac de 32 Go ou plus"], [["Qwen3-30B-A3B-4bit", 17], ["Mistral-Small-3.2-24B-Instruct-2506-4bit", 14], ["Qwen3-Coder-30B-A3B-Instruct-4bit", 17], ["gemma-3-27b-it-qat-4bit", 17]]],
];

function Models() {
  const t = useT();
  const lang = useLang() === "fr" ? 1 : 0;
  const [tier, setTier] = useState(1);
  const [name, models] = TIERS[tier];
  return (
    <section className="block reveal" id="models">
      <h2>{t("Slide to your device.", "Glissez jusqu'à votre appareil.")}</h2>
      <p className="center">{t("These are the models the app suggests for each amount of memory.", "Voici les modèles que l'application suggère selon la mémoire.")}</p>
      <input className="range" type="range" min="0" max="4" value={tier} onChange={(e) => setTier(+e.target.value)}
        aria-label={t("Device memory", "Mémoire de l'appareil")} aria-valuetext={name[lang]} />
      <p className="tier">{name[lang]}</p>
      <ul className="fit" aria-live="polite">
        {models.map(([model, size], i) => (
          <li key={i} className="tilt">
            <span>{USES[i][lang]}</span>
            <strong>{model}</strong>
            <span className="meter"><i style={{ width: `${Math.max(4, (size / 17) * 100)}%` }} /></span>
            <span>{t(`about ${size} GB`, `environ ${String(size).replace(".", ",")} Go`)}</span>
          </li>
        ))}
      </ul>
      <p className="fine center">{t("Sizes are approximate. Speed depends on your device.", "Tailles approximatives. La vitesse dépend de l'appareil.")}</p>
    </section>
  );
}

/* ---------- Robot studio ---------- */

const PARTS = [
  ["look", ["Colours", "Couleurs"], Object.keys(LOOKS)],
  ["head", ["Head", "Tête"], ["soft", "round", "square"]],
  ["ears", ["Ears", "Oreilles"], ["capsule", "round", "cat", "none"]],
  ["antenna", ["Antenna", "Antenne"], ["single", "double", "bolt", "none"]],
  ["extra", ["Accessory", "Accessoire"], ["none", "glasses", "headphones", "crown"]],
];
const NAMES = {
  standard: "Original", sunset: "Crépuscule", forest: "Forêt", ice: "Glace", graphite: "Graphite", soft: "Douce", round: "Ronde", square: "Carrée",
  capsule: "Capsules", cat: "Chat", none: "Aucun", single: "Simple", double: "Double", bolt: "Éclair", glasses: "Lunettes", headphones: "Casque", crown: "Couronne",
};

function Studio({ robot, setRobot }) {
  const t = useT();
  const lang = useLang();
  const label = (value) => (lang === "fr" ? NAMES[value] : value[0].toUpperCase() + value.slice(1));
  const shuffle = () => setRobot(Object.fromEntries(PARTS.map(([key, , values]) => [key, values[Math.floor(Math.random() * values.length)]])));
  return (
    <section className="block studio reveal" id="studio">
      <div className="stage"><Robot size={340} robot={robot} mood="idle" /></div>
      <div>
        <h2>{t("Make it yours.", "Faites-en le vôtre.")}</h2>
        <p>{t("The app lets you dress your companion. Try it here: your choice follows you across this site.",
          "L'application permet d'habiller votre compagnon. Essayez ici : votre choix vous suit sur ce site.")}</p>
        {PARTS.map(([key, title, values]) => (
          <fieldset key={key}>
            <legend>{title[lang === "fr" ? 1 : 0]}</legend>
            {values.map((value) => (
              <button type="button" key={value} aria-pressed={robot[key] === value} onClick={() => setRobot({ ...robot, [key]: value })}>
                {key === "look" && <i style={{ background: `linear-gradient(135deg, ${LOOKS[value].top}, ${LOOKS[value].bottom})` }} />}
                {label(value)}
              </button>
            ))}
          </fieldset>
        ))}
        <button type="button" className="btn ghost" onClick={shuffle}>{t("Surprise me", "Surprenez-moi")}</button>
      </div>
    </section>
  );
}

/* ---------- Skills ---------- */

const CATEGORIES = {
  all: ["All", "Toutes"], development: ["Development", "Développement"], writing: ["Writing", "Rédaction"], research: ["Research", "Recherche"],
  analysis: ["Analysis", "Analyse"], planning: ["Planning", "Planification"], productivity: ["Productivity", "Productivité"],
};

function Skills() {
  const t = useT();
  const lang = useLang() === "fr" ? 1 : 0;
  const [category, setCategory] = useState("all");
  const [picked, setPicked] = useState(0);
  const list = skills.filter(([, , c]) => category === "all" || c === category);
  const [name, summary] = skills[picked];
  return (
    <section className="block reveal">
      <h2>{t(`${skills.length} Skills built in.`, `${skills.length} Skills intégrées.`)}</h2>
      <p className="center">{t("Reusable instructions that teach the assistant a task. They are text: no script ever runs.",
        "Des instructions réutilisables qui apprennent une tâche à l'assistant. Ce sont des textes : aucun script n'est exécuté.")}</p>
      <div className="seg" role="group">
        {Object.entries(CATEGORIES).map(([key, label]) => <button type="button" key={key} aria-pressed={category === key} onClick={() => setCategory(key)}>{label[lang]}</button>)}
      </div>
      <p className="picked" aria-live="polite"><strong>{name}</strong> <span lang="en">{summary}</span></p>
      <ul className="cloud" key={category}>
        {list.map((skill, i) => {
          const index = skills.indexOf(skill);
          return <li key={skill[0]} style={{ "--i": i }}><button type="button" aria-pressed={index === picked} onClick={() => setPicked(index)} onPointerEnter={() => setPicked(index)}>{skill[0]}</button></li>;
        })}
      </ul>
    </section>
  );
}

/* ---------- Real screens ---------- */

const SCREENS = [
  ["shot-ipad-chat.jpg", 1200, 1600, ["Chat", "Discussion"], ["Replies are written on the device, with token count and speed under each one.", "Les réponses sont écrites sur l'appareil, avec le nombre de jetons et la vitesse sous chacune."]],
  ["shot-ipad-models.jpg", 1200, 1600, ["Models", "Modèles"], ["See the size, and whether a model is likely to fit in memory, before you download it.", "Voyez la taille, et si un modèle devrait tenir en mémoire, avant de le télécharger."]],
  ["shot-iphone-chat.jpg", 640, 1391, ["On iPhone", "Sur iPhone"], ["The same app in your pocket, with branches, private chats and dictation.", "La même application dans votre poche, avec branches, discussions privées et dictée."]],
  ["shot-iphone-skills.jpg", 640, 1391, ["Skills", "Skills"], ["Switch Skills on for the task at hand.", "Activez les Skills pour la tâche du moment."]],
];

function Screens() {
  const t = useT();
  const lang = useLang() === "fr" ? 1 : 0;
  const [on, setOn] = useState(0);
  const frame = useRef(null);
  const tilt = (e) => {
    if (calm()) return;
    const box = e.currentTarget.getBoundingClientRect();
    frame.current.style.transform = `rotateY(${((e.clientX - box.left) / box.width - 0.5) * 18}deg) rotateX(${(0.5 - (e.clientY - box.top) / box.height) * 12}deg)`;
  };
  const [file, width, height, , text] = SCREENS[on];
  return (
    <section className="block reveal">
      <h2>{t("The real app.", "La vraie application.")}</h2>
      <div className="seg" role="group">
        {SCREENS.map(([f, , , label], i) => <button type="button" key={f} aria-pressed={on === i} onClick={() => setOn(i)}>{label[lang]}</button>)}
      </div>
      <div className="screen" onPointerMove={tilt} onPointerLeave={() => { frame.current.style.transform = ""; }}>
        <div ref={frame} className={width === 640 ? "frame phone" : "frame"}>
          <img key={file} src={`assets/${file}`} width={width} height={height} alt={text[lang]} />
        </div>
      </div>
      <p className="center">{text[lang]}</p>
    </section>
  );
}

/* ---------- Everything else ---------- */

const ALSO = [
  [["Your documents", "Vos documents"], ["PDFs, text, photos and scans, read on device, with the source passages shown.", "PDF, texte, photos et numérisations, lus sur l'appareil, avec les passages sources."]],
  [["Projects", "Projets"], ["Instructions and documents kept per subject.", "Instructions et documents propres à chaque sujet."]],
  [["Voice", "Voix"], ["Dictation and read aloud.", "Dictée et lecture à voix haute."]],
  [["Lock", "Verrou"], ["Face ID, Touch ID or passcode.", "Face ID, Touch ID ou code."]],
  [["Web search", "Recherche web"], ["Off until you turn it on and agree.", "Désactivée tant que vous ne l'autorisez pas."]],
  [["System", "Système"], ["Widgets, Live Activities and sharing from other apps.", "Widgets, activités en direct et partage depuis d'autres apps."]],
  [["Export", "Export"], ["A reply or a whole chat to PDF, Word or Markdown.", "Une réponse ou une discussion en PDF, Word ou Markdown."]],
  [["For developers", "Pour développeurs"], ["A local OpenAI-compatible API, and MCP tools you approve call by call.", "Une API locale compatible OpenAI et des outils MCP approuvés à chaque appel."]],
];

const FAQ = [
  [["Does it work offline?", "Fonctionne-t-elle sans Internet ?"], ["Yes, once a model is downloaded. Web search and downloads need a connection.", "Oui, une fois le modèle téléchargé. La recherche web et le téléchargement demandent une connexion."]],
  [["Do I need an account?", "Faut-il un compte ?"], ["No.", "Non."]],
  [["Which devices run it?", "Quels appareils ?"], ["Apple devices on macOS 27, iOS 27 or iPadOS 27. The largest usable model depends on memory.", "Les appareils Apple sous macOS 27, iOS 27 ou iPadOS 27. La taille des modèles utilisables dépend de la mémoire."]],
  [["Can I trust the answers?", "Les réponses sont-elles fiables ?"], ["Models can be wrong. Check anything important.", "Les modèles peuvent se tromper. Vérifiez les informations importantes."]],
];

const CLONE = `git clone ${REPO}.git\nopen "Local-MLX/Local MLX.xcodeproj"`;

function Rest() {
  const t = useT();
  const lang = useLang() === "fr" ? 1 : 0;
  const [copied, setCopied] = useState(false);
  const copy = () => navigator.clipboard?.writeText(CLONE).then(() => { setCopied(true); setTimeout(() => setCopied(false), 1800); });
  return (
    <>
      <section className="block reveal">
        <h2>{t("Also inside.", "Et aussi.")}</h2>
        <dl className="also">{ALSO.map(([name, text]) => <div key={name[0]} className="tilt"><dt>{name[lang]}</dt><dd>{text[lang]}</dd></div>)}</dl>
      </section>
      <section className="block get reveal" id="get">
        <h2>{t("Get Local MLX.", "Obtenir Local MLX.")}</h2>
        <p className="center">{t("The app is not on the App Store yet. You can build it with Xcode 27.3 for macOS 27, iOS 27 and iPadOS 27.",
          "L'application n'est pas encore sur l'App Store. Vous pouvez la compiler avec Xcode 27.3 pour macOS 27, iOS 27 et iPadOS 27.")}</p>
        <div className="code">
          <pre><code>{CLONE}</code></pre>
          <button type="button" onClick={copy}>{copied ? t("Copied", "Copié") : t("Copy", "Copier")}</button>
        </div>
      </section>
      <section className="block narrow reveal">
        <h2>{t("Questions.", "Questions.")}</h2>
        {FAQ.map(([q, a]) => <details key={q[0]}><summary>{q[lang]}</summary><p>{a[lang]}</p></details>)}
      </section>
    </>
  );
}

export function Home() {
  const [robot, setRobot] = useState(() => {
    try { return { ...DEFAULT_ROBOT, ...JSON.parse(store.get("robot") ?? "{}") }; } catch { return DEFAULT_ROBOT; }
  });
  useEffect(() => { store.set("robot", JSON.stringify(robot)); }, [robot]);
  return (
    <>
      <Hero robot={robot} />
      <Flow />
      <Screens />
      <Models />
      <Skills />
      <Studio robot={robot} setRobot={setRobot} />
      <Rest />
    </>
  );
}
