import { createRoot } from "react-dom/client";
import { Shell } from "./Shell.jsx";
import { Home } from "./Home.jsx";
import { Contact, Docs, License, Privacy, Terms } from "./Pages.jsx";
import "./styles.css";

const PAGES = { home: Home, docs: Docs, privacy: Privacy, license: License, terms: Terms, contact: Contact };
const name = document.body.dataset.page;
const Page = PAGES[name] ?? Home;

createRoot(document.getElementById("root")).render(
  <Shell page={name}>
    <Page />
  </Shell>,
);
