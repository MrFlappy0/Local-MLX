import { useEffect, useRef, useState } from "react";
import { REPO, useLang, useT } from "./Shell.jsx";
import license from "../../../LICENSE?raw";
import privacy from "./content/privacy.html?raw";
import docs from "./content/docs.html?raw";

/** Our own HTML, written in English with French in `data-fr`. */
function Written({ html }) {
  const lang = useLang();
  const ref = useRef(null);
  useEffect(() => {
    ref.current.querySelectorAll("[data-fr]").forEach((el) => {
      el.dataset.en ??= el.innerHTML;
      el.innerHTML = lang === "fr" ? el.dataset.fr : el.dataset.en;
    });
  }, [lang]);
  useEffect(() => { if (location.hash) document.getElementById(location.hash.slice(1))?.scrollIntoView(); }, []);
  // Memoised markup: React must not rewrite it and lose the translation.
  const [markup] = useState(() => ({ __html: html }));
  return <div ref={ref} className="doc" dangerouslySetInnerHTML={markup} />;
}

function Head({ title, intro }) {
  return <header className="page-head"><h1>{title}</h1>{intro && <p className="lede">{intro}</p>}</header>;
}

function Articles({ items }) {
  const lang = useLang() === "fr" ? 1 : 0;
  return (
    <div className="doc narrow">
      {items.map(([id, title, text]) => (
        <section key={id} id={id}>
          <h2>{title[lang]}</h2>
          {text[lang].split("\n").map((line) => <p key={line}>{line}</p>)}
        </section>
      ))}
    </div>
  );
}

export function Docs() {
  return <Written html={docs} />;
}

export function Privacy() {
  const t = useT();
  return (
    <>
      <Written html={privacy} />
      <div className="doc narrow">
        <section id="website">
          <h2>{t("This website", "Ce site web")}</h2>
          <p>{t("This site sets no cookies and runs no analytics or third-party scripts. Your language, theme and robot are kept in your browser's local storage, and you can clear them at any time.",
            "Ce site ne dépose aucun cookie et n'utilise ni mesure d'audience ni script tiers. Votre langue, votre thème et votre robot sont conservés dans le stockage local de votre navigateur, que vous pouvez vider à tout moment.")}</p>
          <p>{t("It is hosted by GitHub Pages. GitHub records visitors' IP addresses for security; see the GitHub Privacy Statement.",
            "Il est hébergé par GitHub Pages. GitHub enregistre l'adresse IP des visiteurs à des fins de sécurité ; voir la déclaration de confidentialité de GitHub.")}{" "}
            <a href="https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement">{t("Read it", "La lire")}</a></p>
        </section>
      </div>
    </>
  );
}

export function License() {
  const t = useT();
  return (
    <>
      <Head title={t("MIT License", "Licence MIT")} intro={t("Use, change and share Local MLX, as long as the notice below stays with it.",
        "Utilisez, modifiez et partagez Local MLX, tant que la mention ci-dessous l'accompagne.")} />
      <div className="doc narrow">
        <pre className="license" lang="en">{license}</pre>
        <h2>{t("Third-party software and models", "Logiciels et modèles tiers")}</h2>
        <p>{t("The app is built on MLX Swift and other open-source packages, each under its own license. Models you download from Hugging Face are not part of Local MLX: each has its own license and terms, which you should read before using it.",
          "L'application repose sur MLX Swift et d'autres paquets open source, chacun sous sa propre licence. Les modèles téléchargés depuis Hugging Face ne font pas partie de Local MLX : chacun a sa licence et ses conditions, à lire avant usage.")}</p>
      </div>
    </>
  );
}

const TERMS = [
  ["scope", ["What these terms cover", "Ce que couvrent ces conditions"],
    ["These terms apply to the Local MLX app and to this website. The source code is licensed under the MIT License. If the app is distributed through the App Store, Apple's Standard Licensed Application End User License Agreement also applies.",
     "Ces conditions s'appliquent à l'application Local MLX et à ce site. Le code source est sous licence MIT. Si l'application est distribuée par l'App Store, le contrat de licence standard d'Apple s'applique aussi."]],
  ["answers", ["Answers written by AI", "Réponses écrites par une IA"],
    ["Models can be wrong, incomplete or offensive. Check anything important. The answers are not medical, legal or financial advice.",
     "Les modèles peuvent se tromper, être incomplets ou choquants. Vérifiez tout ce qui compte. Les réponses ne sont pas un avis médical, juridique ou financier."]],
  ["use", ["Your responsibility", "Votre responsabilité"],
    ["You choose the models, documents and tools you use. Follow the law and the license of each model, and do not use the app to harm others.",
     "Vous choisissez les modèles, documents et outils utilisés. Respectez la loi et la licence de chaque modèle, et n'utilisez pas l'application pour nuire à autrui."]],
  ["warranty", ["No warranty", "Absence de garantie"],
    ["The software is provided as is, without warranty. As far as the law allows, the author is not liable for damage resulting from its use. Nothing here limits rights the law gives you.",
     "Le logiciel est fourni en l'état, sans garantie. Dans les limites permises par la loi, l'auteur n'est pas responsable des dommages liés à son usage. Rien ici ne limite les droits que la loi vous accorde."]],
  ["notice", ["Legal notice", "Mentions légales"],
    ["Publisher: Théo Noël.\nHosting: GitHub Pages, GitHub, Inc., 88 Colin P. Kelly Jr. Street, San Francisco, CA 94107, United States.\nContact: see the contact page.",
     "Éditeur : Théo Noël.\nHébergeur : GitHub Pages, GitHub, Inc., 88 Colin P. Kelly Jr. Street, San Francisco, CA 94107, États-Unis.\nContact : voir la page contact."]],
  ["changes", ["Changes", "Évolutions"], ["Last updated 27 December 2026.", "Dernière mise à jour le 27 décembre 2026."]],
];

export function Terms() {
  const t = useT();
  return (
    <>
      <Head title={t("Terms of use and legal notice", "Conditions d'utilisation et mentions légales")} />
      <Articles items={TERMS} />
    </>
  );
}

const KINDS = [["bug", "Report a bug", "Signaler un bug"], ["idea", "Suggest something", "Proposer une idée"], ["help", "Ask for help", "Demander de l'aide"]];

export function Contact() {
  const t = useT();
  const lang = useLang();
  const [kind, setKind] = useState("bug");
  const [title, setTitle] = useState("");
  const [body, setBody] = useState("");
  const send = (event) => {
    event.preventDefault();
    const query = new URLSearchParams({ title: `[${kind}] ${title}`, body });
    location.href = `${REPO}/issues/new?${query}`;
  };
  return (
    <>
      <Head title={t("Contact and support", "Contact et assistance")} intro={t("Questions and bug reports go through GitHub.", "Les questions et les bugs passent par GitHub.")} />
      <form className="doc narrow form" onSubmit={send}>
        <div className="seg" role="group">
          {KINDS.map(([key, en, fr]) => <button type="button" key={key} aria-pressed={kind === key} onClick={() => setKind(key)}>{lang === "fr" ? fr : en}</button>)}
        </div>
        <label>{t("Subject", "Sujet")}<input required value={title} onChange={(e) => setTitle(e.target.value)} maxLength="120" /></label>
        <label>{t("Message", "Message")}<textarea required rows="7" value={body} onChange={(e) => setBody(e.target.value)} maxLength="4000" /></label>
        <p className="fine">{t("This opens a pre-filled issue on GitHub, which is public and needs a GitHub account. Do not include private information.",
          "Ceci ouvre un ticket prérempli sur GitHub, public et qui demande un compte GitHub. N'y mettez rien de privé.")}</p>
        <button className="btn" type="submit">{t("Continue on GitHub", "Continuer sur GitHub")}</button>
        <h2>{t("Security problem?", "Problème de sécurité ?")}</h2>
        <p>{t("Please report it privately, not in a public issue.", "Signalez-le en privé, pas dans un ticket public.")}{" "}
          <a href={`${REPO}/security/advisories/new`}>{t("Open a private security report", "Ouvrir un signalement privé")}</a></p>
      </form>
    </>
  );
}
