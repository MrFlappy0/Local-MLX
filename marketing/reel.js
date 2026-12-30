// 12 s motion reel, 1080x1920 (or 886x1920): hook, three product scenes, end card. ?t=seconds picks the instant.
const { s, blobs } = stage();
const tl = gsap.timeline({ paused: true, defaults: { duration: .8, ease: 'expo.out' } });
const scene = () => el(s, 'layer', { opacity: 0 });
const rise = (node, at) => tl.from(node.querySelectorAll('.word>i'), { yPercent: 115, rotate: 6, stagger: .07 }, at);
const enter = (node, at) => tl.set(node, { opacity: 1 }, at);
const leave = (node, at) => tl.to(node, { opacity: 0, scale: 1.12, filter: 'blur(24px)', duration: .35, ease: 'power3.in' }, at - .35);

tl.to(blobs[0], { x: 60 * U, y: 50 * U, scale: 1.3, duration: 12, ease: 'sine.inOut' }, 0)
  .to(blobs[1], { x: -55 * U, y: -70 * U, duration: 12, ease: 'sine.inOut' }, 0)
  .fromTo($('.grid'), { rotate: 0, scale: 1 }, { rotate: 8, scale: 1.25, duration: 12, ease: 'none' }, 0);

const hook = scene();
const orb = el(hook, '', { position: 'absolute', left: '50%', top: '50%', width: `${30 * U}px`, height: `${30 * U}px`, margin: `${-15 * U}px`, borderRadius: '50%', border: `${U / 2}px solid var(--accent)` });
const headline = words(hook, 'title', BRAND.hook, { top: `${H * .38}px`, fontSize: `${12.5 * U}px` });
enter(hook, 0);
tl.fromTo(orb, { scale: 0, opacity: 1 }, { scale: 9, opacity: 0, duration: 1.4 }, 0);
rise(headline, .15);
tl.to(headline, { scale: 1.07, duration: 2, ease: 'none' }, .4);
leave(hook, 2.6);

const moves = [
  { from: { y: H, rotateX: 45, rotateZ: -12 }, to: { rotateY: -12, rotateZ: 3 } },
  { from: { x: W, rotateY: -65 }, to: { rotateY: 12, rotateZ: -3 } },
  { from: { scale: 2.4, y: 40 * U }, to: { rotateY: 0, scale: 1.05 } },
];
BRAND.shots.slice(0, 3).forEach((shot, n) => {
  const at = 2.6 + n * 2.4, end = at + 2.4, node = scene();
  const title = words(node, 'title', shot.title, { top: `${H * .075}px`, fontSize: `${10 * U}px` });
  const width = 68 * U;
  const p = phone(node, shot.img, width, (W - width) / 2, H * .3);
  gsap.set(p, { transformPerspective: 260 * U });
  enter(node, at);
  rise(title, at + .05);
  tl.from(p, { ...moves[n].from, duration: 1.3 }, at)
    .to(p, { ...moves[n].to, y: -5 * U, duration: 1.8, ease: 'sine.inOut' }, at + .7)
    .fromTo(p, { '--shine': '-20%' }, { '--shine': '110%', duration: 1.2, ease: 'power2.inOut' }, at + .8);
  (shot.chips || []).forEach((text, c) => {
    const chip = el(node, 'chip', { [c % 2 ? 'right' : 'left']: `${4 * U}px`, top: `${c % 2 ? H * .86 : H * .3 - 6 * U}px` }, text);
    tl.from(chip, { x: (c % 2 ? 1 : -1) * 60 * U, scale: .5, opacity: 0, ease: 'back.out(1.6)' }, at + .55 + c * .25)
      .to(chip, { y: -4 * U, duration: 1.4, ease: 'none' }, at + 1);
  });
  leave(node, end);
});

const end = scene();
const icon = el(end, '', { position: 'absolute', left: `${32 * U}px`, top: `${H * .26}px` }, `<img src="${BRAND.icon}" alt="" style="width:${36 * U}px">`);
const name = words(end, 'title', BRAND.name, { top: `${H * .5}px`, fontSize: `${13 * U}px` });
const tag = el(end, 'sub', { position: 'absolute', left: `${10 * U}px`, right: `${10 * U}px`, top: `${H * .61}px` }, BRAND.tagline);
enter(end, 9.8);
tl.from(icon, { scale: 0, rotate: -40, duration: 1, ease: 'back.out(1.7)' }, 9.8);
rise(name, 10.1);
tl.from(tag, { y: 8 * U, opacity: 0 }, 10.4).set({}, {}, 12);

tl.seek(+Q.get('t') || 0, false);
