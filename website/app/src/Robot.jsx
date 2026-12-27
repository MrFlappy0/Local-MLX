import { useEffect, useId, useRef, useState } from "react";

/** The app's avatar, redrawn from LocalMLXShared/LocalMLXAvatar.swift with the same proportions. */
export const LOOKS = {
  standard: { top: "#7d73ff", bottom: "#1cbdc7", glow: "#8cffdb", visor: "#12142b" },
  sunset: { top: "#ff8a5c", bottom: "#d9468f", glow: "#ffe08a", visor: "#2a1020" },
  forest: { top: "#6fdc8c", bottom: "#1c8f7a", glow: "#e6ff8c", visor: "#0d201b" },
  ice: { top: "#b9e2ff", bottom: "#5b8def", glow: "#ffffff", visor: "#0f1a33" },
  graphite: { top: "#a7adba", bottom: "#4a5060", glow: "#7ee7ff", visor: "#14161d" },
};
export const DEFAULT_ROBOT = { look: "standard", head: "soft", ears: "capsule", antenna: "single", extra: "none" };

export function Robot({ size = 320, mood = "idle", robot = DEFAULT_ROBOT, follow = true }) {
  const id = useId();
  const ref = useRef(null);
  const [gaze, setGaze] = useState({ x: 0, y: 0 });
  const [asleep, setAsleep] = useState(false);
  const look = LOOKS[robot.look] ?? LOOKS.standard;
  const current = asleep && mood === "idle" ? "sleeping" : mood;
  const fill = `url(#${id})`;

  useEffect(() => {
    if (!follow || matchMedia("(prefers-reduced-motion: reduce)").matches) return undefined;
    let timer;
    const rest = () => { clearTimeout(timer); setAsleep(false); timer = setTimeout(() => setAsleep(true), 20000); };
    const move = (e) => {
      const box = ref.current.getBoundingClientRect();
      const unit = (v) => Math.max(-1, Math.min(1, v / 380));
      setGaze({ x: unit(e.clientX - box.left - box.width / 2), y: unit(e.clientY - box.top - box.height / 2) });
      rest();
    };
    rest();
    addEventListener("pointermove", move, { passive: true });
    return () => { removeEventListener("pointermove", move); clearTimeout(timer); };
  }, [follow]);

  const radius = robot.head === "square" ? 13 : 30;
  const eyeY = current === "sleeping" ? 55 : 49;
  return (
    <svg ref={ref} className={`robot ${current}`} width={size} height={size} viewBox="0 0 100 100" aria-hidden="true">
      <defs>
        <linearGradient id={id} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stopColor={look.top} /><stop offset="1" stopColor={look.bottom} />
        </linearGradient>
      </defs>
      <g className="bob">
        <g style={{ transform: `translate(${gaze.x * 3}px, ${gaze.y * 2.5}px) rotate(${gaze.x * 7}deg)`, transformOrigin: "50px 90px" }} className="lean">
          {robot.antenna !== "none" && (robot.antenna === "double" ? [-16, 16] : [0]).map((angle) => (
            <g key={angle} transform={`rotate(${angle} 50 22)`}>
              {robot.antenna === "bolt"
                ? <path d="M54 1 43 14h6l-3 10 12-14h-6z" fill={look.glow} />
                : <><rect x="47.7" y="12" width="4.6" height="11" rx="2.3" fill={fill} /><circle className="beacon" cx="50" cy="9" r="6" fill={look.glow} /></>}
            </g>
          ))}
          {robot.ears === "capsule" && [8.5, 78.5].map((x) => <rect key={x} x={x} y="41" width="13" height="26" rx="6.5" fill={fill} />)}
          {robot.ears === "round" && [15, 85].map((x) => <circle key={x} cx={x} cy="54" r="9.5" fill={fill} />)}
          {robot.ears === "cat" && <><path d="M18 34 22 9l20 15z" fill={fill} /><path d="M82 34 78 9 58 24z" fill={fill} /></>}
          {robot.head === "round"
            ? <ellipse cx="50" cy="55" rx="39" ry="35" fill={fill} stroke="#fff5" />
            : <rect x="11" y="20" width="78" height="70" rx={radius} fill={fill} stroke="#fff5" />}
          <rect x="20" y="38" width="60" height="38" rx={robot.head === "square" ? 9 : 17} fill={look.visor} />
          <g style={{ transform: `translate(${gaze.x * 4.5}px, ${gaze.y * 3}px)` }} className="face" fill={look.glow}>
            {[35.5, 56.5].map((x) => (
              <rect key={x} className="eye" x={x} y={eyeY} width="8" height={current === "sleeping" ? 2 : 13} rx={current === "sleeping" ? 1 : 4} />
            ))}
            <rect className="mouth" x="43" y="66.5" width="14" height="3" rx="1.5" opacity=".85" />
          </g>
          {robot.extra === "glasses" && <g fill="none" stroke="#fff" strokeWidth="2"><circle cx="39.5" cy="55.5" r="9" /><circle cx="60.5" cy="55.5" r="9" /><path d="M48.5 55h3" /></g>}
          {robot.extra === "crown" && <path d="M31 24 29 8l11 8 10-12 10 12 11-8-2 16z" fill="#ffd45c" />}
          {robot.extra === "headphones" && <g stroke="#e9ecf5" fill="#e9ecf5"><path d="M13 52a37 37 0 0 1 74 0" fill="none" strokeWidth="4" /><rect x="6" y="46" width="12" height="22" rx="6" /><rect x="82" y="46" width="12" height="22" rx="6" /></g>}
        </g>
      </g>
    </svg>
  );
}
