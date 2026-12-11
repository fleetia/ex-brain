// changeset version이 올린 package.json 버전을 plugin marketplace 항목에 복사한다.
// Claude 앱과 Claude Code는 이 version 문자열이 바뀔 때만 새 버전을 받는다.
import { readFileSync, writeFileSync } from "node:fs";

const { version } = JSON.parse(readFileSync("package.json", "utf8"));
const path = ".claude-plugin/marketplace.json";
const marketplace = JSON.parse(readFileSync(path, "utf8"));
for (const plugin of marketplace.plugins) {
  plugin.version = version;
}
writeFileSync(path, `${JSON.stringify(marketplace, null, 2)}\n`);
console.log(`plugin version → ${version}`);
