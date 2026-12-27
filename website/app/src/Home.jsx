import { useEffect, useRef, useState } from "react";
import { REPO, useLang, useT } from "./Shell.jsx";
import skills from "./skills.json";

const useFr = () => (useLang() === "fr" ? 1 : 0);

/* ---------- Hero ---------- */

function Hero() {
  const t = useT();
  const stage = useRef(null);

  // The devices settle into place as the page scrolls: 0 at the top, 1 once scrolled.
  useEffect(() => {
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) return undefined;
    let frame = 0;
    const update = () => { frame = 0; stage.current?.style.setProperty("--p", Math.min(1, scrollY / 420).toFixed(3)); };
    const onScroll = () => { frame ||= requestAnimationFrame(update); };
    update();
    addEventListener("scroll", onScroll, { passive: true });
    return () => { removeEventListener("scroll", onScroll); cancelAnimationFrame(frame); };
  }, []);

  return (
    <section className="hero">
      <h1>{t("AI that stays", "Une IA qui reste")}<br />{t("on your device.", "sur votre appareil.")}</h1>
      <p className="lede">{t("Open models running on your iPhone, iPad and Mac. No account, and no connection needed once a model is downloaded.",
        "Des modèles ouverts sur votre iPhone, iPad et Mac. Sans compte, et sans connexion une fois le modèle téléchargé.")}</p>
      <p className="actions">
        <a className="btn" href="#get">{t("Get the app", "Obtenir l'application")}</a>
        <a className="more" href={REPO}>{t("View the source on GitHub", "Voir le code sur GitHub")}</a>
      </p>
      <div className="trio" ref={stage}>
        <div className="phone side left"><img src="assets/shot-iphone-models.jpg" width="640" height="1391" alt={t("Model suggestions on iPhone", "Suggestions de modèles sur iPhone")} /></div>
        <div className="phone mid"><img src="assets/shot-iphone-chat.jpg" width="640" height="1391" alt={t("A chat answered on iPhone", "Une discussion sur iPhone")} /></div>
        <div className="phone side right"><img src="assets/shot-iphone-skills.jpg" width="640" height="1391" alt={t("Built-in Skills on iPhone", "Les Skills intégrées sur iPhone")} /></div>
      </div>
    </section>
  );
}

/* ---------- Tour: the text scrolls, the screen follows ---------- */

const STEPS = [
  ["shot-ipad-chat.jpg", ["Answers written on the device.", "Des réponses écrites sur l'appareil."],
    ["An MLX model, or Apple Intelligence where available, writes each reply. Token count and speed sit under every answer.",
     "Un modèle MLX, ou Apple Intelligence quand il est disponible, rédige chaque réponse. Nombre de jetons et vitesse s'affichent dessous."]],
  ["shot-ipad-models.jpg", ["Know before you download.", "Sachez avant de télécharger."],
    ["Browse MLX models on Hugging Face. See the size, and whether a model is likely to fit in memory.",
     "Parcourez les modèles MLX de Hugging Face. Voyez la taille, et si le modèle devrait tenir en mémoire."]],
  ["shot-iphone-skills.jpg", ["Teach it how you work.", "Apprenez-lui votre façon de travailler."],
    ["Skills are reusable instructions for code, writing and planning. They are text: no script ever runs.",
     "Les Skills sont des instructions réutilisables pour le code, la rédaction et la planification. Du texte : aucun script n'est exécuté."]],
];

function Tour() {
  const fr = useFr();
  const [on, setOn] = useState(0);
  const root = useRef(null);
  useEffect(() => {
    const seen = new IntersectionObserver((entries) => entries.forEach((e) => e.isIntersecting && setOn(+e.target.dataset.i)), { rootMargin: "-45% 0px -45% 0px" });
    root.current.querySelectorAll("[data-i]").forEach((el) => seen.observe(el));
    return () => seen.disconnect();
  }, []);
  return (
    <section className="tour" id="tour" ref={root}>
      <div className="tour-text">
        {STEPS.map(([file, title, text], i) => (
          <article key={file} data-i={i} className={on === i ? "on" : ""}>
            <h2>{title[fr]}</h2>
            <p>{text[fr]}</p>
            <img className="inline-shot" loading="lazy" src={`assets/${file}`} width={file.includes("ipad") ? 1200 : 640} height={file.includes("ipad") ? 1600 : 1391} alt={title[fr]} />
          </article>
        ))}
      </div>
      <div className="tour-view" aria-hidden="true">
        {STEPS.map(([file], i) => (
          <img key={file} src={`assets/${file}`} alt="" className={`${file.includes("ipad") ? "pad" : "phone-shot"} ${on === i ? "on" : ""}`} />
        ))}
      </div>
    </section>
  );
}

/* ---------- Privacy ---------- */

const STAYS = [["Your messages and the replies", "Vos messages et les réponses"], ["Your documents, OCR and dictation", "Vos documents, l'OCR et la dictée"],
  ["Downloaded models", "Les modèles téléchargés"], ["Keys, in the Keychain", "Les clés, dans le trousseau"]];
const LEAVES = [["Finding and downloading models on Hugging Face", "La recherche et le téléchargement de modèles sur Hugging Face"],
  ["Web search, after you agree", "La recherche web, après votre accord"], ["iCloud Drive sync, if you enable it", "La synchronisation iCloud Drive, si activée"],
  ["Importing a Skill from GitHub", "L'import d'une Skill depuis GitHub"]];

function Privacy() {
  const t = useT();
  const fr = useFr();
  return (
    <section className="private">
      <div className="wrap">
        <h2>{t("Private by design.", "Privé par conception.")}</h2>
        <div className="two">
          <div><h3>{t("Stays on your device", "Reste sur votre appareil")}</h3><ul>{STAYS.map((x) => <li key={x[0]}>{x[fr]}</li>)}</ul></div>
          <div><h3>{t("Uses the internet, when you ask", "Utilise Internet, à votre demande")}</h3><ul>{LEAVES.map((x) => <li key={x[0]}>{x[fr]}</li>)}</ul></div>
        </div>
        <a className="more" href="privacy.html">{t("Read the privacy policy", "Lire la politique de confidentialité")}</a>
      </div>
    </section>
  );
}

/* ---------- Models (mirrors DeviceModelRecommendations.swift) ---------- */

const USES = [["Quick chat", "Discussion"], ["Documents", "Documents"], ["Coding", "Code"], ["Images", "Images"]];
const TIERS = [
  [["iPhone or iPad under 8 GB", "iPhone ou iPad de moins de 8 Go"], [["Qwen3-0.6B-4bit", .4], ["LFM2.5-1.2B-Instruct-4bit", .7], ["Qwen2.5-Coder-1.5B-Instruct-4bit", .9], ["SmolVLM2-500M-Video-Instruct-mlx", 1]]],
  [["iPhone or iPad, 8 GB or more", "iPhone ou iPad, 8 Go ou plus"], [["Llama-3.2-3B-Instruct-4bit", 1.8], ["Qwen3-4B-4bit", 2.3], ["Qwen2.5-Coder-1.5B-Instruct-4bit", .9], ["Qwen2.5-VL-3B-Instruct-4bit", 1.8]]],
  [["Mac under 16 GB", "Mac de moins de 16 Go"], [["Llama-3.2-3B-Instruct-4bit", 1.8], ["Qwen3-4B-4bit", 2.3], ["Qwen2.5-Coder-1.5B-Instruct-4bit", .9], ["gemma-4-e2b-it-4bit", 3.6]]],
  [["Mac with 16 to 31 GB", "Mac de 16 à 31 Go"], [["Qwen3-8B-4bit", 4.6], ["Qwen3-14B-4bit", 7.9], ["Qwen2.5-Coder-7B-Instruct-4bit", 4.3], ["gemma-4-e4b-it-4bit", 5.2]]],
  [["Mac with 32 GB or more", "Mac de 32 Go ou plus"], [["Qwen3-30B-A3B-4bit", 17], ["Mistral-Small-3.2-24B-Instruct-2506-4bit", 14], ["Qwen3-Coder-30B-A3B-Instruct-4bit", 17], ["gemma-3-27b-it-qat-4bit", 17]]],
];

const SHORT = [["iPhone, iPad < 8 GB", "iPhone, iPad < 8 Go"], ["iPhone, iPad 8 GB+", "iPhone, iPad 8 Go +"], ["Mac < 16 GB", "Mac < 16 Go"], ["Mac 16–31 GB", "Mac 16–31 Go"], ["Mac 32 GB+", "Mac 32 Go +"]];

function Models() {
  const t = useT();
  const fr = useFr();
  const [tier, setTier] = useState(1);
  const [name, models] = TIERS[tier];
  return (
    <section className="wrap section" id="models">
      <h2>{t("A model that fits your device.", "Un modèle adapté à votre appareil.")}</h2>
      <p className="sub">{t("The suggestions the app makes for each amount of memory.", "Les suggestions de l'application selon la mémoire.")}</p>
      <div className="seg" role="group" aria-label={t("Device memory", "Mémoire de l'appareil")}>
        {SHORT.map((label, i) => <button type="button" key={label[0]} aria-pressed={tier === i} onClick={() => setTier(i)}>{label[fr]}</button>)}
      </div>
      <table className="models" aria-live="polite">
        <caption className="sr">{name[fr]}</caption>
        <thead><tr><th>{t("For", "Pour")}</th><th>{t("Model", "Modèle")}</th><th>{t("Size", "Taille")}</th></tr></thead>
        <tbody>
          {models.map(([model, size], i) => (
            <tr key={i}><td>{USES[i][fr]}</td><th scope="row">{model}</th><td>{t(`${size} GB`, `${String(size).replace(".", ",")} Go`)}</td></tr>
          ))}
        </tbody>
      </table>
      <p className="fine">{t("Sizes are approximate. Speed depends on your device.", "Tailles approximatives. La vitesse dépend de l'appareil.")}</p>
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
  const fr = useFr();
  const [category, setCategory] = useState("development");
  const list = skills.filter(([, , c]) => category === "all" || c === category);
  return (
    <section className="wrap section">
      <h2>{t(`${skills.length} Skills, built in.`, `${skills.length} Skills intégrées.`)}</h2>
      <p className="sub">{t("Pick one for the task at hand, or import your own.", "Choisissez celle qu'il vous faut, ou importez la vôtre.")}</p>
      <div className="seg" role="group">
        {Object.entries(CATEGORIES).map(([key, label]) => <button type="button" key={key} aria-pressed={category === key} onClick={() => setCategory(key)}>{label[fr]}</button>)}
      </div>
      <dl className="rows">
        {list.map(([name, summary]) => <div key={name}><dt lang="en">{name}</dt><dd lang="en">{summary}</dd></div>)}
      </dl>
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
  const fr = useFr();
  const [copied, setCopied] = useState(false);
  const copy = () => navigator.clipboard?.writeText(CLONE).then(() => { setCopied(true); setTimeout(() => setCopied(false), 1800); });
  return (
    <>
      <section className="wrap section">
        <h2>{t("Also in the app.", "Aussi dans l'application.")}</h2>
        <dl className="rows">{ALSO.map(([name, text]) => <div key={name[0]}><dt>{name[fr]}</dt><dd>{text[fr]}</dd></div>)}</dl>
      </section>
      <section className="get" id="get">
        <div className="wrap">
          <h2>{t("Get Local MLX.", "Obtenir Local MLX.")}</h2>
          <p className="sub">{t("Free and open source. It is not on the App Store yet: build it with Xcode 27.3 for macOS 27, iOS 27 and iPadOS 27.",
            "Gratuit et open source. Pas encore sur l'App Store : compilez-la avec Xcode 27.3 pour macOS 27, iOS 27 et iPadOS 27.")}</p>
          <div className="code">
            <pre><code>{CLONE}</code></pre>
            <button type="button" onClick={copy}>{copied ? t("Copied", "Copié") : t("Copy", "Copier")}</button>
          </div>
        </div>
      </section>
      <section className="wrap section narrow">
        <h2>{t("Questions and answers.", "Questions et réponses.")}</h2>
        {FAQ.map(([q, a]) => <details key={q[0]}><summary>{q[fr]}</summary><p>{a[fr]}</p></details>)}
      </section>
    </>
  );
}

export function Home() {
  return (
    <>
      <Hero />
      <Tour />
      <Privacy />
      <Models />
      <Skills />
      <Rest />
    </>
  );
}
