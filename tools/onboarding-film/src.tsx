import React from "react";
import {AbsoluteFill, Composition, Easing, OffthreadVideo, interpolate, registerRoot, staticFile, useCurrentFrame} from "remotion";
import timeline from "./timeline.json";
import {DialogFilm} from "./dialog-film";

type Shot = [frame: number, centerX: number, centerY: number, scale: number];
const points: Shot[] = [
  [0, 550, 320, 1.17], [57, 550, 320, 1.17],
  [79, 713, 409, 1.71], [154, 713, 409, 1.71],
  [178, 477, 241, 1.66], [263, 477, 241, 1.66],
];
const ease = {easing: Easing.bezier(0.24, 0.08, 0.25, 1), extrapolateLeft: "clamp", extrapolateRight: "clamp"} as const;

function FinderFilm() {
  const frame = useCurrentFrame();
  const times = points.map(([at]) => at);
  const x = interpolate(frame, times, points.map(([, center]) => center), ease);
  const y = interpolate(frame, times, points.map(([, , center]) => center), ease);
  const scale = interpolate(frame, times, points.map(([, , , zoom]) => zoom), ease);
  const returnFrame = 153;
  const keyOpacity = interpolate(frame, [returnFrame - 10, returnFrame - 4, returnFrame + 7, returnFrame + 15], [0, 1, 1, 0], ease);

  return <AbsoluteFill style={{background: "linear-gradient(145deg, #edf5ff 8%, #c7d5f0 56%, #c3bde9 100%)"}}>
    <div style={{position: "absolute", inset: 22, overflow: "hidden", borderRadius: 26,
      background: "#d6e2f3", boxShadow: "0 16px 36px #25366335", border: "1px solid #edf3ff"}}>
      <div style={{
        position: "absolute", left: "50%", top: "50%", width: 1100, height: 640,
        transform: `translate(${-x * scale}px, ${-y * scale}px) scale(${scale})`, transformOrigin: "0 0",
      }}>
        <OffthreadVideo muted src={staticFile("live/finder.mp4")} style={{width: "100%", height: "100%"}}/>
      </div>
    </div>
    {keyOpacity > 0 && <div style={{position: "absolute", right: 54, bottom: 52, opacity: keyOpacity,
      scale: frame >= returnFrame && frame < returnFrame + 5 ? "0.93" : "1",
      display: "flex", alignItems: "center", gap: 15, padding: "8px 18px", borderRadius: 15,
      background: "#17223a", border: "1px solid #ffffff7a", boxShadow: "0 3px 12px #18213755",
      color: "#fff", font: "650 32px system-ui, sans-serif"}}>
      <span style={{fontSize: 44}}>↵</span> return
    </div>}
  </AbsoluteFill>;
}

function Root() {
  return <>
    <Composition id={timeline.dialog.id} component={DialogFilm} width={1440} height={810}
      fps={timeline.fps} durationInFrames={timeline.dialog.frames}/>
    <Composition id={timeline.finder.id} component={FinderFilm} width={1440} height={810}
      fps={timeline.fps} durationInFrames={timeline.finder.frames}/>
  </>;
}
registerRoot(Root);
