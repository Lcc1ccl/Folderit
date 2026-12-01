import React, {type CSSProperties, type ReactNode} from "react";
import {AbsoluteFill, Composition, Easing, interpolate, registerRoot, useCurrentFrame} from "remotion";

const ink = "#183934";
const mint = "#397f70";
const paper = "#fafbf6";
const ease = Easing.bezier(0.2, 0.78, 0.18, 1);
const blend = (frame: number, start: number, end: number) =>
  interpolate(frame, [start, end], [0, 1], {easing: ease, extrapolateLeft: "clamp", extrapolateRight: "clamp"});

function Folder({scale = 1}: {scale?: number}) {
  return <span style={{width: 82 * scale, height: 60 * scale, display: "inline-flex", position: "relative", flexShrink: 0}}>
    <span style={{position:"absolute", top:0, left:0, width:"43%", height:"24%", borderRadius:6*scale, background:"#226f69"}}/>
    <span style={{position:"absolute", inset:"11% 0 0", borderRadius:9*scale, background:"linear-gradient(145deg,#88d3be,#3e9b8c)", boxShadow:"inset 0 3px 0 #a9e1cd, 0 2px 3px #143f341a"}}/>
  </span>;
}

function Window({heading, style, children}: {heading:string, style:CSSProperties, children:ReactNode}) {
  return <div style={{position:"absolute", width:636, overflow:"hidden", border:"2px solid #d9e3d7",
    background:paper, borderRadius:25, boxShadow:"0 18px 36px #0527222b", ...style}}>
    <div style={{height:57, display:"flex", gap:9, alignItems:"center", paddingLeft:23, borderBottom:"2px solid #dce4dc", background:"#ecf0e8"}}>
      {["#d6a28f","#d3ba82","#a3bba1"].map(color=><div key={color} style={{width:13,height:13,borderRadius:9,background:color}}/>)}
      <span style={{fontSize:25,fontWeight:640,marginLeft:18}}>{heading}</span>
    </div>
    {children}
  </div>;
}

function DocumentIcon() {
  return <span style={{background:"#f2f5ef",width:29,height:35,border:"2px solid #8a9f96",borderRadius:5,
    backgroundImage:"repeating-linear-gradient(0deg,transparent 0 6px,#b0c2b7 6px 8px)",backgroundSize:"14px 17px",
    backgroundPosition:"center",backgroundRepeat:"no-repeat"}}/>;
}

// Show the user's two deliberate actions. During automatic navigation there
// is no cursor on the panel, so a viewer can tell which work Folderit does.
function Pointer({x, y, opacity, click}: {x:number, y:number, opacity:number, click:number}) {
  return <span style={{position:"absolute", left:x, top:y, opacity, transform:"scale("+(1-click*0.13)+")",
    transformOrigin:"top left", filter:"drop-shadow(0 2px 2px #00292066)"}}>
    <span style={{display:"block", width:24, height:35, background:"#fafdf8",
      clipPath:"polygon(0 0,100% 64%,60% 68%,78% 94%,60% 100%,40% 72%,12% 93%)"}}>
      <span style={{position:"absolute", left:3, top:5, width:18, height:25, background:ink,
        clipPath:"polygon(0 0,100% 63%,56% 65%,77% 94%,62% 100%,40% 69%,12% 90%)"}}/>
    </span>
  </span>;
}

function Demo() {
  const f = useCurrentFrame();
  const focus = blend(f, 15, 40);
  const reveal = blend(f, 76, 107);
  const landed = blend(f, 113, 145);
  const search = blend(f, 182, 204);
  const result = blend(f, 209, 226);
  const pick = blend(f, 240, 254);
  const settle = blend(f, 260, 281);
  const visibleSearch = search * (1-settle);
  return <AbsoluteFill style={{fontFamily:'-apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif',
    color:ink, fontSize:30, background:"radial-gradient(ellipse at 75% 25%,#d4e3cb,#aeccc1 70%,#9cbdb1)"}}>
    <Window heading="Finder" style={{left:146 - 117*reveal, top:59 - 32*reveal, opacity:1-0.52*reveal,
      transformOrigin:"top left", transform:"scale("+(1-0.24*reveal)+")"}}>
      <div style={{height:238,display:"flex",alignItems:"center",justifyContent:"space-evenly"}}>
        {["资料","项目素材","归档"].map((name,i)=><div key={name} style={{display:"flex",flexDirection:"column",gap:15,
          alignItems:"center",padding:"19px 12px",borderRadius:15,background:i===1?"rgba(43,117,98,"+(0.14*focus)+")":"transparent"}}>
          <Folder/><span style={{fontWeight:i===1?660:480}}>{name}</span></div>)}
      </div>
    </Window>
    <Window heading="打开文件" style={{left:206, top:81 + (1-reveal)*57 - visibleSearch*32, opacity:reveal,
      transform:"scale("+(0.94+0.06*reveal)+")"}}>
      <div style={{padding:"18px 25px 21px",fontSize:27}}>
        <div style={{display:"flex",alignItems:"center",gap:14,color:mint,fontWeight:660,marginBottom:10}}>
          <Folder scale={0.46}/><span>{f<125?"文稿":"项目素材"}</span>
        </div>
        {["封面设计.pdf", "拍摄清单.txt"].map((name,i)=><div key={name} style={{height:51,display:"flex",alignItems:"center",
          gap:14,paddingLeft:15,borderRadius:9,background:i===0?"rgba(43,117,98,"+(0.17*settle)+")":"transparent",opacity:landed}}>
          <DocumentIcon/>{name}</div>)}
      </div>
    </Window>
    <div style={{position:"absolute",left:248,top:324 - visibleSearch*38, width:553,background:"#183f37",
      color:"white",borderRadius:16,padding:"12px 21px",display:"flex",alignItems:"center",gap:14,
      boxShadow:"0 7px 17px #092c2533",opacity:landed}}>
      <span style={{width:22,height:22,borderRadius:22,border:"3px solid #a6dbca",position:"relative",marginRight:4}}>
        <span style={{position:"absolute",width:12,height:3,background:"#a6dbca",top:19,left:16,transform:"rotate(46deg)"}}/>
      </span>
      <span style={{fontSize:27,color:visibleSearch>0.1?"white":"#d2e5da"}}>{visibleSearch<0.2?"搜索文件或文件夹":f<194?"封":"封面"}</span>
    </div>
    <div style={{position:"absolute",left:248,top:342,width:553,display:"flex",alignItems:"center",gap:14,padding:"10px 21px",
      color:ink,fontSize:26,borderRadius:12,background:pick>0.5?"#a6dac4":paper,opacity:result*(1-settle),transform:"translateY("+((1-result)*-6)+"px)"}}>
      <DocumentIcon/>封面设计.pdf
    </div>
    <Pointer x={552 - 66*blend(f,0,22)} y={283 - 61*blend(f,0,22)}
      opacity={1-blend(f,40,60)} click={Math.sin(Math.PI*blend(f,18,35))}/>
    <Pointer x={780-165*blend(f,157,181)-66*blend(f,216,239)}
      y={384-47*blend(f,157,181)+26*blend(f,216,239)}
      opacity={blend(f,153,166)*(1-blend(f,253,267))} click={Math.sin(Math.PI*blend(f,178,194))}/>
    <span style={{position:"absolute",left:711,top:346,padding:"0 10px 3px",borderRadius:7,fontSize:27,
      border:"2px solid #819e91", color:ink, background:"#f6faf3", opacity:blend(f,230,242)*(1-settle)}}>↩</span>
  </AbsoluteFill>;
}

function Root() {
  return <Composition id="FinderToPanel" component={Demo} width={960} height={540}
    fps={30} durationInFrames={321}/>;
}
registerRoot(Root);
