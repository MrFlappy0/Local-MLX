// Motion storyboard: hero intro, offline scene (pinned), screen gallery (sideways), Skill names drift.
// Without JavaScript or with reduced motion the page stays complete and still.
(() => {
  const { gsap, ScrollTrigger } = window;
  if (!gsap || !ScrollTrigger) return;
  gsap.registerPlugin(ScrollTrigger);
  const $ = (selector) => document.querySelector(selector);
  const $$ = (selector) => [...document.querySelectorAll(selector)];
  const reveal = (trigger, start = "top 75%") => ({ scrollTrigger: { trigger, start, once: true } });

  function splitWords(title) {
    title.querySelectorAll("[lang]").forEach((span) => {
      if (span.querySelector(".word")) return;
      const words = span.textContent.trim().split(/\s+/);
      span.replaceChildren(
        ...words.flatMap((word) => {
          const mask = document.createElement("span");
          mask.className = "word";
          mask.append(Object.assign(document.createElement("i"), { textContent: word }));
          return [mask, " "];
        }),
      );
    });
  }

  function hero() {
    splitWords($(".hero h1"));
    gsap.timeline({ defaults: { ease: "expo.out", duration: 1.1 } })
      .from(".hero h1 .word > i", { yPercent: 120, rotation: 7, stagger: 0.08 })
      .fromTo(".pulse", { scale: 0.3, opacity: 0.8 }, { scale: 1.9, opacity: 0, stagger: 0.28, duration: 1.8, ease: "power2.out" }, 0.3)
      .from(".hero .front", { y: 220, rotationX: 38, rotationY: -28, autoAlpha: 0, duration: 1.5 }, 0.2)
      .from(".hero .back", { x: -120, y: 80, rotation: -6, autoAlpha: 0, duration: 1.4 }, 0.55)
      .from(".hero .lede, .hero .actions", { y: 28, autoAlpha: 0, stagger: 0.12 }, 0.5)
      .fromTo(".hero .cover", { scaleY: 1 }, { scaleY: 0, duration: 2.4, ease: "steps(14)" }, 1.1)
      .from(".hero .chip", { scale: 0.4, autoAlpha: 0, ease: "back.out(1.8)", duration: 0.7 }, 2.6);
    const leave = { trigger: ".hero-stage", start: "top top", end: "bottom top", scrub: true };
    gsap.to(".hero-devices", { yPercent: -12, rotationY: 14, ease: "none", scrollTrigger: leave });
  }

  function offline() {
    const section = $(".offline");
    const beats = $$(".beat");
    const activate = (index) => beats.forEach((beat, i) => beat.classList.toggle("on", i === index));
    section.classList.add("live");
    activate(0);
    const radius = () => $(".orbit").offsetWidth * 0.56;
    const at = (element) => (Number.parseFloat(element.style.getPropertyValue("--a")) * Math.PI) / 180;
    const timeline = gsap.timeline({
      defaults: { ease: "none" },
      scrollTrigger: {
        trigger: section, start: "top top", end: "+=260%", pin: true, scrub: 0.6, invalidateOnRefresh: true,
        onUpdate: (self) => activate(self.progress < 0.34 ? 0 : self.progress < 0.62 ? 1 : 2),
      },
    });
    timeline
      // 1. The model arrives.
      .fromTo(".packets i", { x: (i, el) => Math.cos(at(el)) * radius(), y: (i, el) => Math.sin(at(el)) * radius(), opacity: 1 },
        { x: 0, y: 0, opacity: 0.2, duration: 2.4, stagger: 0.09, ease: "power1.in", immediateRender: true }, 0)
      .fromTo(".offline .cover", { scaleY: 1 }, { scaleY: 1, duration: 0.1 }, 0)
      // 2. The network is cut: the ring closes and what was still outside stays outside.
      .fromTo(".ring-shut", { strokeDashoffset: 1 }, { strokeDashoffset: 0, duration: 2 }, 3.4)
      .fromTo(".offline-chip", { scale: 0, autoAlpha: 0 }, { scale: 1, autoAlpha: 1, duration: 0.8, ease: "back.out(2)" }, 4.6)
      // 3. The reply is written anyway.
      .to(".offline .cover", { scaleY: 0, duration: 3.4, ease: "steps(14)", immediateRender: false }, 6.2)
      .to(".orbit .phone", { scale: 1.08, duration: 3.4 }, 6.2)
      .to({}, { duration: 0.6 });
    return () => section.classList.remove("live");
  }

  function gallery() {
    const section = $(".gallery");
    const track = $(".track");
    section.classList.add("live");
    const distance = () => Math.max(0, track.scrollWidth - document.documentElement.clientWidth);
    const slide = gsap.to(track, {
      x: () => -distance(), ease: "none",
      scrollTrigger: { trigger: section, start: "top top", end: () => `+=${distance()}`, pin: true, scrub: 0.6, invalidateOnRefresh: true },
    });
    $$(".shot img").forEach((img) =>
      gsap.fromTo(img, { rotationY: -28, scale: 0.86, transformPerspective: 900 }, {
        rotationY: 28, scale: 0.86, ease: "none", keyframes: { "50%": { rotationY: 0, scale: 1 } },
        scrollTrigger: { trigger: img, containerAnimation: slide, start: "left right", end: "right left", scrub: true },
      }),
    );
    return () => section.classList.remove("live");
  }

  function drift() {
    $$(".drift p").forEach((row, i) =>
      gsap.fromTo(row, { xPercent: i ? -38 : -4 }, {
        xPercent: i ? -4 : -38, ease: "none",
        scrollTrigger: { trigger: ".drift", start: "top bottom", end: "bottom top", scrub: 0.8 },
      }),
    );
    $$(".count").forEach((node) => {
      const total = Number(node.textContent);
      gsap.from(node, { textContent: 0, snap: { textContent: 1 }, duration: 1.4, ease: "power2.out", ...reveal(node.closest("h2"), "top 85%"), onInterrupt: () => (node.textContent = total) });
    });
  }

  gsap.matchMedia().add(
    { motion: "(prefers-reduced-motion: no-preference)", wide: "(min-width: 52.01rem) and (min-height: 40rem)", tall: "(min-height: 40rem)" },
    ({ conditions }) => {
      if (!conditions.motion) return undefined;
      const cleanups = [];
      // Created in page order so pinned sections push the later triggers down correctly.
      if ($(".hero")) hero();
      // A pinned screen must fit: short viewports keep the static scene.
      if ($(".offline") && conditions.tall) cleanups.push(offline());
      if ($(".boundary")) gsap.from(".stays li, .route", { x: (i, el) => (el.matches("li") ? -30 : 30), opacity: 0, stagger: 0.07, duration: 0.6, ...reveal(".boundary", "top 70%") });
      if ($(".gallery") && conditions.wide) cleanups.push(gallery());
      else $$(".shot img").forEach((img) => gsap.from(img, { y: 70, rotation: 4, autoAlpha: 0, duration: 0.9, ease: "expo.out", ...reveal(img, "top 90%") }));
      if ($(".reel")) gsap.fromTo(".reel video", { scale: 0.82, rotationY: -22, transformPerspective: 1000 }, { scale: 1, rotationY: 0, ease: "none", scrollTrigger: { trigger: ".reel", start: "top bottom", end: "center center", scrub: true } });
      if ($(".tiers")) gsap.fromTo(".gauge", { "--grow": 0 }, { "--grow": 1, duration: 0.9, ease: "power3.out", stagger: 0.05, ...reveal(".tiers", "top 80%") });
      if ($(".drift")) drift();
      return () => cleanups.forEach((cleanup) => cleanup());
    },
  );
  addEventListener("load", () => ScrollTrigger.refresh());
})();
