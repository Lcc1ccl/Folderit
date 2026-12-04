import React from "react";
import {AbsoluteFill, Img, OffthreadVideo, interpolate, staticFile, useCurrentFrame} from "remotion";
import timeline from "./timeline.json";

const fit = 1440 / 1456;
const {trimBefore} = timeline.dialog;

export function DialogFilm() {
  const frame = useCurrentFrame() + trimBefore;
  // The cut from Downloads to Assets is at frame 140 in the recording.
  const highlight = interpolate(frame, [139, 146, 176, 192], [0, 1, 1, 0], {
    extrapolateLeft: "clamp", extrapolateRight: "clamp",
  });
  return <AbsoluteFill style={{background: "#d4e0f1"}}>
    <div style={{position: "absolute", top: (810 - 800 * fit) / 2, width: 1456, height: 800,
      transform: `scale(${fit})`, transformOrigin: "top left"}}>
      <OffthreadVideo muted src={staticFile("live/dialog.mp4")} trimBefore={trimBefore}
        style={{width: "100%", height: "100%"}}/>
      {[
        {left: 267, top: 78, width: 80, height: 33},
        {left: 922, top: 203, width: 240, height: 34},
      ].map((bounds) => <div key={bounds.left} style={{position: "absolute", ...bounds, opacity: highlight,
        border: "2px solid #c0ceff", borderRadius: 8, boxShadow: "0 0 10px #8eaaff80"}}/>)}
      {frame >= 328 && <Img src={staticFile("live/squoosh-result.png")} style={{position: "absolute",
        left: 526, top: 48, width: 896, height: 565,
        opacity: interpolate(frame, [328, 338], [0, 1], {extrapolateRight: "clamp"})}}/>}
    </div>
  </AbsoluteFill>;
}
