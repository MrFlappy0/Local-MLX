// Motion storyboard: hero intro, memory scene (pinned), screen gallery (sideways), Skill names drift.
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
    // The window and phone arrive, then the reply writes itself: the product answering is the intro.
    gsap.timeline({ defaults: { ease: "expo.out", duration: 1.1 } })
      .from(".hero h1 .word > i", { yPercent: 120, rotation: 5, stagger: 0.06 })
      .from(".hero .lede, .hero .actions", { y: 24, autoAlpha: 0, stagger: 0.12 }, 0.35)
      .from(".hero-pad", { y: 140, autoAlpha: 0, duration: 1.4 }, 0.4)
      .from(".hero-phone", { y: 220, autoAlpha: 0, duration: 1.4 }, 0.6)
      .fromTo(".hero .cover", { scaleY: 1 }, { scaleY: 0, duration: 2.2, ease: "steps(14)" }, 1.3);
    // Leaving the hero, the window steps back and the phone passes in front of it.
    const leave = () => ({ trigger: ".hero-devices", start: "top 30%", end: "bottom top", scrub: true });
    gsap.to(".hero-pad", { scale: 0.9, transformOrigin: "50% 100%", ease: "none", scrollTrigger: leave() });
    gsap.to(".hero-phone", { yPercent: -14, ease: "none", scrollTrigger: leave() });
  }

  function scene() {
    const section = $(".scene");
    const steps = $$(".step");
    const gauge = $(".mem-live");
    const activate = (index) => {
      steps.forEach((step, i) => step.classList.toggle("on", i === index));
      gauge.dataset.step = String(index);
    };
    section.classList.add("live");
    activate(0);
    // The weights load into the gauge as the stage arrives, then each scroll third is one step.
    gsap.fromTo(gauge, { "--fill": 0 }, { "--fill": 1, ease: "none", scrollTrigger: { trigger: section, start: "top 40%", end: "top top", scrub: true } });
    ScrollTrigger.create({
      trigger: section, start: "top top", end: "+=300%", pin: true, invalidateOnRefresh: true,
      onUpdate: (self) => activate(self.progress < 0.34 ? 0 : self.progress < 0.67 ? 1 : 2),
    });
    return () => {
      section.classList.remove("live");
      activate(0);
    };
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
      gsap.fromTo(img, { rotationY: -18, scale: 0.9, transformPerspective: 900 }, {
        rotationY: 18, scale: 0.9, ease: "none", keyframes: { "50%": { rotationY: 0, scale: 1 } },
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
  }

  gsap.matchMedia().add(
    { motion: "(prefers-reduced-motion: no-preference)", wide: "(min-width: 52.01rem) and (min-height: 40rem)", tall: "(min-height: 40rem)" },
    ({ conditions }) => {
      if (!conditions.motion) return undefined;
      const cleanups = [];
      // Created in page order so pinned sections push the later triggers down correctly.
      if ($(".hero")) hero();
      // A pinned screen must fit: short viewports keep the static scene.
      if ($(".scene") && conditions.tall) cleanups.push(scene());
      if ($(".gallery") && conditions.wide) cleanups.push(gallery());
      else $$(".shot img").forEach((img) => gsap.from(img, { y: 70, rotation: 4, autoAlpha: 0, duration: 0.9, ease: "expo.out", ...reveal(img, "top 90%") }));
      if ($(".boundary")) gsap.from(".stays li, .route", { x: (i, el) => (el.matches("li") ? -30 : 30), opacity: 0, stagger: 0.07, duration: 0.6, ...reveal(".boundary", "top 70%") });
      if ($(".tiers")) gsap.fromTo(".gauge", { "--grow": 0 }, { "--grow": 1, duration: 0.9, ease: "power3.out", stagger: 0.05, ...reveal(".tiers", "top 80%") });
      if ($(".drift")) drift();
      return () => cleanups.forEach((cleanup) => cleanup());
    },
  );
  addEventListener("load", () => ScrollTrigger.refresh());
})();
