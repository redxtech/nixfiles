import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { crc32 } from "node:zlib";

const site = "https://assets.sunbird.tools";
const loaderName = "libphoenix-linux-x86_64.so";
const loaderUrl = `${site}/plugins/${loaderName}`;

async function download(url) {
  const response = await fetch(url, {
    redirect: "error",
    signal: AbortSignal.timeout(60_000),
  });
  if (!response.ok) {
    throw new Error(`The request for ${url} failed with HTTP ${response.status}.`);
  }
  return response;
}

export async function updatePackage(directory) {
  const [discordManifest, sunbirdManifest] = await Promise.all(
    ["discord.json", "version.json"].map(async (file) =>
      (await download(`${site}/${file}`)).json(),
    ),
  );

  const phoenix = discordManifest.distros?.["linux-x86_64"];
  const discordUrl = /^https:\/\/[a-z]+\.dl2\.discordapp\.net\/distro\/phoenix\/[a-z]+\/linux\/x64\/[0-9.]+\/full\.distro$/;
  if (
    typeof phoenix?.version !== "string" || !/^\d+(\.\d+)+$/.test(phoenix.version) ||
    typeof phoenix.url !== "string" || !discordUrl.test(phoenix.url) ||
    typeof phoenix.sha256 !== "string" || !/^[a-f0-9]{64}$/.test(phoenix.sha256)
  ) {
    throw new Error("Sunbird's Discord manifest has no valid x86-64 Linux pin.");
  }

  const version = sunbirdManifest.loader;
  const checksum = sunbirdManifest.loader_crcs?.[loaderName];
  if (
    typeof version !== "string" || !/^\d{4}\.\d{2}\.\d{2}\.\d{4}-[a-f0-9]+$/.test(version) ||
    !Number.isInteger(checksum) || checksum < 0 || checksum > 0xffffffff
  ) {
    throw new Error("Sunbird's version manifest has no valid x86-64 Linux loader pin.");
  }
  const loader = new Uint8Array(await (await download(loaderUrl)).arrayBuffer());
  if (crc32(loader) !== checksum) {
    throw new Error("The Sunbird loader does not match the checksum in the version manifest.");
  }

  const pins = {
    "discord-phoenix": {
      version: phoenix.version,
      url: phoenix.url,
      hash: `sha256-${Buffer.from(phoenix.sha256, "hex").toString("base64")}`,
    },
    sunbird: {
      version,
      url: loaderUrl,
      hash: `sha256-${createHash("sha256").update(loader).digest("base64")}`,
    },
  };
  const path = join(directory, "pins.json");
  const text = `${JSON.stringify(pins, null, 2)}\n`;
  const summary = `Discord Phoenix ${phoenix.version}, Sunbird ${version}`;
  if (readFileSync(path, "utf8") === text) return summary;

  // replace both pins at once so Nix never reads half of a pair
  const temporary = mkdtempSync(join(directory, ".update-"));
  try {
    const next = join(temporary, "pins.json");
    writeFileSync(next, text);
    renameSync(next, path);
  } finally {
    rmSync(temporary, { recursive: true });
  }

  // update-pkgs builds only the requested package and reverts all edits on failure
  const requested = process.env.UPDATE_NIX_ATTR_PATH;
  const sibling = requested === "discord-phoenix" ? "sunbird"
    : requested === "sunbird" ? "discord-phoenix" : null;
  if (sibling) {
    execFileSync("nix", ["build", "--no-link", "--no-write-lock-file", `.#${sibling}`], {
      stdio: "inherit",
    });
  }
  return summary;
}
