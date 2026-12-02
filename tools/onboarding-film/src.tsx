import React, {type ReactNode} from "react";
import {AbsoluteFill, Composition, Easing, Img, OffthreadVideo, Sequence, interpolate, registerRoot, staticFile, useCurrentFrame} from "remotion";
import timeline from "./timeline.json";

const still = (name: string) => staticFile(`captures/${name}.png`);
const ease = Easing.bezier(0.25, 0.1, 0.25, 1);
const progress = (frame: number, start: number, end: number) =>
  interpolate(frame, [start, end], [0, 1], {easing: ease, extrapolateLeft: "clamp", extrapolateRight: "clamp"});

type Framing = {left: number; top: number; width: number};

function Capture({name, framing}: {name: string; framing: Framing}) {
  return <Img src={still(name)} style={{position: "absolute", display: "block", height: "auto", ...framing}}/>;
}

// These keycaps annotate input. All window chrome, files, highlights and search
// results in the composition are pixels from the recorded operation.
function Keystroke({children, opacity}: {children: ReactNode; opacity: number}) {
  return <div style={{position: "absolute", bottom: 30, right: 34, opacity,
    display: "flex", alignItems: "center", gap: 9, color: "#fff",
    fontFamily: '-apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif', fontSize: 31,
    padding: "6px 17px", borderRadius: 12, background: "rgba(21,21,24,0.92)",
    border: "1px solid rgba(255,255,255,0.4)", boxShadow: "0 2px 6px #0005"}}>
    {children}
  </div>;
}

function Finder() {
  const f = useCurrentFrame();
  const move = progress(f, 5, 41);
  const framing = {left: 12 - 10 * move, top: 15 - 13 * move, width: 1340 + 245 * move};
  return <>
    <Capture name={f < 53 ? "finder-selected" : "finder-inside"} framing={framing}/>
    <Keystroke opacity={progress(f, 30, 38) * (1 - progress(f, 59, 68))}>⌘ ↓</Keystroke>
  </>;
}

function AutomaticNavigation() {
  const f = useCurrentFrame();
  const closer = progress(f, 4, 28);
  const framing = {left: 14 - 10 * closer, top: 15 - 10 * closer, width: 1320 + 230 * closer};
  if (f >= 120) return <Capture name="panel-project" framing={framing}/>;
  return <OffthreadVideo muted src={staticFile("captures/auto-location.mp4")}
    style={{position: "absolute", height: "auto", ...framing}}/>;
}

function FileSearch() {
  const f = useCurrentFrame();
  if (f >= 146) {
    const closer = progress(f, 170, 200);
    const framing = {left: 53 - 48 * closer, top: 4, width: 854 + 555 * closer};
    if (f < 193) {
      return <Sequence from={146} durationInFrames={47} layout="none">
        <OffthreadVideo muted src={staticFile("captures/return-selection.mp4")}
          style={{position: "absolute", height: "auto", ...framing}}/>
      </Sequence>;
    }
    return <Capture name="panel-selected" framing={framing}/>;
  }

  // The separate NSPanel is anchored 5 points above the Open sheet. Both
  // were captured at 2x. Keep that relationship as the camera moves in.
  const zoom = 0.68 + 0.38 * progress(f, 5, 52);
  const originX = 19;
  const originY = 13;
  const panelY = 298; // 288px expanded window plus 10px gap
  const barY = 200;   // lower edge is fixed when the results expand upwards
  const clicked = f >= 49;
  const pulse = progress(f, 32, 47);
  return <>
    {clicked ? <Capture name="search-result" framing={{left: originX, top: originY, width: 1760 * zoom}}/> : <>
      <Capture name="search-panel" framing={{left: originX, top: originY + panelY * zoom, width: 1760 * zoom}}/>
      <Capture name="search-bar" framing={{left: originX, top: originY + barY * zoom, width: 704 * zoom}}/>
      {f >= 32 && f < 48 && <div style={{position: "absolute", left: originX + 200 * zoom - 22,
        top: originY + (barY + 44) * zoom - 22, width: 44, height: 44, borderRadius: "50%",
        border: "3px solid white", opacity: 1 - pulse, transform: `scale(${0.4 + pulse})`}}/>}
    </>}
    <Keystroke opacity={progress(f, 113, 123) * (1 - progress(f, 138, 145))}>↩</Keystroke>
  </>;
}

function Demo() {
  const [, panel, search] = timeline.stageStarts;
  return <AbsoluteFill style={{overflow: "hidden", backgroundColor: "#202021"}}>
    <Sequence name="Finder · 打开目录" from={0} durationInFrames={panel}><Finder/></Sequence>
    <Sequence name="打开面板 · 自动定位" from={panel} durationInFrames={search - panel}><AutomaticNavigation/></Sequence>
    <Sequence name="Folderit · 搜索并选中" from={search} durationInFrames={timeline.frames - search}><FileSearch/></Sequence>
  </AbsoluteFill>;
}

function Root() {
  return <Composition id="FinderToPanel" component={Demo} width={960} height={540}
    fps={timeline.fps} durationInFrames={timeline.frames}/>;
}
registerRoot(Root);
