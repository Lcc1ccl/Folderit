import {spawnSync} from "node:child_process";
import {mkdirSync} from "node:fs";
import {fileURLToPath} from "node:url";
import {join} from "node:path";
const dir = fileURLToPath(new URL("./", import.meta.url));
const output = fileURLToPath(new URL("../../scripts/resources/Guide/", import.meta.url));
mkdirSync(output, {recursive: true});
const browser = process.env.REMOTION_BROWSER_EXECUTABLE;
function render(args) {
  const command = join(dir, "node_modules/.bin/remotion");
  const result = spawnSync(command, [...args, ...(browser ? ["--browser-executable=" + browser] : [])],
    {cwd: dir, stdio: "inherit"});
  if (result.status !== 0) process.exit(result.status ?? 1);
}
for (const [index, frame] of [52, 160, 246].entries()) {
  render(["still", "src.tsx", "FinderToPanel", join(output, "stage-" + (index+1) + ".png"), "--frame=" + frame]);
}
render(["render", "src.tsx", "FinderToPanel", join(output, "FinderToPanel.mp4"),
  "--codec=h264", "--crf=17", "--pixel-format=yuv420p", "--concurrency=4", "--muted"]);
