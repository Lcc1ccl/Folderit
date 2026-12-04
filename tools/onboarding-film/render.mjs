import {spawn} from "node:child_process";
import {cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync} from "node:fs";
import {dirname, join} from "node:path";
import {fileURLToPath} from "node:url";

const dir = fileURLToPath(new URL("./", import.meta.url));
const timeline = JSON.parse(readFileSync(join(dir, "timeline.json"), "utf8"));
const remotion = join(dir, "node_modules/.bin/remotion");
const output = fileURLToPath(new URL("../../scripts/resources/Guide", import.meta.url));
const clips = [timeline.dialog, timeline.finder].map((clip, index) => {
  const prefix = index === 0 ? "" : "finder-";
  return {
    ...clip,
    movie: `${clip.id}.mp4`,
    stills: [
      ...clip.stillFrames.map((frame, i) => [`${prefix}stage-${i + 1}.png`, frame]),
      [`${prefix}completed.png`, clip.frames - 1],
    ],
  };
});
const browser = process.env.REMOTION_BROWSER_EXECUTABLE;
const browserArgs = browser ? [`--browser-executable=${browser}`] : [];

let activeChild;
let interrupted;
let publishing = false;
for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    if (publishing) return;
    interrupted = signal;
    activeChild?.kill(signal);
  });
}

function run(command, args, capture = false) {
  if (interrupted) throw new Error(`Export interrupted by ${interrupted}`);
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, {
      cwd: dir,
      stdio: capture ? ["ignore", "pipe", "inherit"] : "inherit",
      detached: publishing,
    });
    activeChild = child;
    let stdout = "";
    child.stdout?.setEncoding("utf8").on("data", (chunk) => { stdout += chunk; });
    child.once("error", reject);
    child.once("close", (code, signal) => {
      activeChild = undefined;
      if (code === 0 && !interrupted) resolve(stdout);
      else reject(new Error(`${command} ${args[0]} exited with ${signal ?? interrupted ?? code}`));
    });
  });
}

// The CLI ships its own ffprobe. Decode and count all frames so truncated media
// cannot replace the version used by the application.
async function probe(path) {
  const json = await run(remotion, ["ffprobe", "-v", "error", "-count_frames", "-show_entries",
    "stream=codec_type,codec_name,width,height,r_frame_rate,nb_read_frames", "-of", "json", path], true);
  const {streams} = JSON.parse(json);
  if (streams.length !== 1 || streams[0].codec_type !== "video" || !streams[0].width || !streams[0].height) {
    throw new Error(`Expected exactly one video or image stream in ${path}`);
  }
  return streams[0];
}

mkdirSync(dirname(output), {recursive: true});
const work = mkdtempSync(join(dirname(output), ".guide-render-"));
const ready = join(work, "Guide");
try {
  mkdirSync(ready);
  const args = process.argv.slice(2);
  if (args.length && (args.length !== 1 || args[0] !== "--dialog")) {
    throw new Error("Usage: npm run render -- [--dialog]");
  }
  const selectedClips = args.length ? clips.slice(0, 1) : clips;
  for (const {id, frames, movie, stills} of selectedClips) {
    for (const [name, frame] of stills) {
      await run(remotion, ["still", "src.tsx", id, join(ready, name), `--frame=${frame}`, ...browserArgs]);
    }
    await run(remotion, ["render", "src.tsx", id, join(ready, movie),
      "--codec=h264", "--crf=17", "--pixel-format=yuv420p", "--concurrency=4", "--muted", ...browserArgs]);

    const video = await probe(join(ready, movie));
    const [num, den] = video.r_frame_rate.split("/").map(Number);
    if (video.codec_name !== "h264" || num / den !== timeline.fps || Number(video.nb_read_frames) !== frames) {
      throw new Error(`Expected ${movie} in H.264 at ${timeline.fps} fps with ${frames} frames; received ${JSON.stringify(video)}`);
    }
    for (const [name] of stills) {
      const image = await probe(join(ready, name));
      if (image.codec_name !== "png" || Number(image.nb_read_frames) !== 1 ||
          image.width !== video.width || image.height !== video.height) {
        throw new Error(`Invalid still ${name}: ${JSON.stringify(image)}`);
      }
    }
  }

  if (existsSync(output)) {
    // Keep files outside the set managed by this export.
    for (const name of readdirSync(output)) {
      if (!existsSync(join(ready, name))) cpSync(join(output, name), join(ready, name), {recursive: true});
    }
  }
  // Use the project's Swift toolchain for a same-volume replacement of the
  // complete directory, as in the macOS application packaging script. Once
  // publication begins let the atomic replacement finish even after Ctrl+C.
  publishing = true;
  await run("swift", ["-e", `
    import Foundation
    let files = FileManager.default
    let new = URL(fileURLWithPath: CommandLine.arguments[1])
    let old = URL(fileURLWithPath: CommandLine.arguments[2])
    if files.fileExists(atPath: old.path) {
        _ = try files.replaceItemAt(old, withItemAt: new, options: .usingNewMetadataOnly)
    } else {
        try files.moveItem(at: new, to: old)
    }
  `, ready, output]);
  console.log(`Exported ${selectedClips.length} video(s) and their stills to ${output}`);
} finally {
  rmSync(work, {recursive: true, force: true});
}
