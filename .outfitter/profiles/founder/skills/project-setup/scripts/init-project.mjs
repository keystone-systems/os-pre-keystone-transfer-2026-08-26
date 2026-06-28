#!/usr/bin/env node
import { cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, rmSync, statSync } from "node:fs";
import { join, resolve } from "node:path";
import { tmpdir } from "node:os";
import { spawnSync } from "node:child_process";

const args = parseArgs(process.argv.slice(2));

if (args.help) {
	printHelp();
	process.exit(0);
}

const projectFolder = resolve(args.projectFolder ?? process.cwd());
const target = join(projectFolder, "main");
const worktrees = join(projectFolder, "worktrees");
const repoUrl = args.repoUrl ?? process.env.LINK_TEMPLATE_REPO_URL ?? "https://github.com/ai-outfitter/link.git";
const ref = args.ref ?? process.env.LINK_TEMPLATE_REF ?? "main";

if (existsSync(target) && !mainRepoIsEmptyOrGitOnly(target) && !args.force) {
	fail(`Main repo is not empty: ${target}. Re-run only after explicit approval with --force.`);
}

ensureDirectoryAvailable(worktrees, "Worktrees folder");
mkdirSync(worktrees, { recursive: true });

const tempRoot = mkTempDir();
const linkCheckout = join(tempRoot, "link");

console.log(`SOURCE: ${repoUrl}#${ref}`);
console.log(`PROJECT_FOLDER: ${projectFolder}`);
console.log(`MAIN_REPO: ${target}`);
console.log(`WORKTREES: ${worktrees}`);

run("git", ["clone", "--depth", "1", "--filter=blob:none", "--sparse", "--branch", ref, repoUrl, linkCheckout]);
run("git", ["-C", linkCheckout, "sparse-checkout", "set", "code/project-repo-template", ".outfitter", ".deepwork/schemas"]);

const template = join(linkCheckout, "code", "project-repo-template");
const targetDeepReview = join(template, "deepreview.template.yml");
requireDir(template, "Link project template");
requireFile(targetDeepReview, "Link target DeepReview template");
requireDir(join(linkCheckout, ".outfitter", "profiles"), "Link source .outfitter/profiles");
requireDir(join(linkCheckout, ".outfitter", "prompts"), "Link source .outfitter/prompts");
requireDir(join(linkCheckout, ".deepwork", "schemas"), "Link source .deepwork/schemas");

mkdirSync(target, { recursive: true });
copyDirectoryContents(template, target);
replacePath(join(target, ".deepreview"), targetDeepReview);

replacePath(join(target, ".outfitter"), join(linkCheckout, ".outfitter"));
mkdirSync(join(target, ".deepwork"), { recursive: true });
replacePath(join(target, ".deepwork", "schemas"), join(linkCheckout, ".deepwork", "schemas"));

ensureGitRepo(target);

console.log("COPIED: code/project-repo-template/.");
console.log("MATERIALIZE: code/project-repo-template/deepreview.template.yml -> .deepreview");
console.log("OVERLAY: .outfitter/ from Link source");
console.log("OVERLAY: .deepwork/schemas/ from Link source");
console.log("STATUS:");
run("git", ["-C", target, "status", "--short"], { allowFailure: false });

function parseArgs(argv) {
	const parsed = { force: false, help: false };
	for (let i = 0; i < argv.length; i += 1) {
		const arg = argv[i];
		if (arg === "--project-folder") parsed.projectFolder = argv[++i];
		else if (arg === "--repo-url") parsed.repoUrl = argv[++i];
		else if (arg === "--ref") parsed.ref = argv[++i];
		else if (arg === "--force") parsed.force = true;
		else if (arg === "--help" || arg === "-h") parsed.help = true;
		else fail(`Unknown argument: ${arg}`);
	}
	return parsed;
}

function printHelp() {
	console.log(`Usage: init-project.mjs [--project-folder <path>] [--repo-url <url>] [--ref <ref>] [--force]

Creates a Link-governed project folder layout:

  <project-folder>/
    main/       git repository on branch main
    worktrees/  sibling git worktree container

When --project-folder is omitted, the current working directory is used as the
project folder. Project-specific names and docs are written by the DeepWork init
workflow after the baseline is copied.

Defaults:
  --repo-url  ${process.env.LINK_TEMPLATE_REPO_URL ?? "https://github.com/ai-outfitter/link.git"}
  --ref       ${process.env.LINK_TEMPLATE_REF ?? "main"}
`);
}

function fail(message) {
	console.error(message);
	process.exit(2);
}

function mkTempDir() {
	return mkdtempSync(join(tmpdir(), "link-project-setup-"));
}

function run(command, commandArgs, options = {}) {
	const result = spawnSync(command, commandArgs, {
		stdio: "inherit",
		encoding: "utf8",
	});
	if (result.status !== 0 && !options.allowFailure) {
		process.exit(result.status ?? 1);
	}
	return result;
}

function requireDir(path, label) {
	if (!existsSync(path) || !statSync(path).isDirectory()) fail(`${label} not found: ${path}`);
}

function requireFile(path, label) {
	if (!existsSync(path) || !statSync(path).isFile()) fail(`${label} not found: ${path}`);
}

function ensureDirectoryAvailable(path, label) {
	if (existsSync(path) && !statSync(path).isDirectory()) fail(`${label} exists but is not a directory: ${path}`);
}

function mainRepoIsEmptyOrGitOnly(path) {
	if (!existsSync(path)) return true;
	if (!statSync(path).isDirectory()) fail(`Main repo exists but is not a directory: ${path}`);
	const entries = readdirSync(path).filter((entry) => entry !== ".DS_Store");
	return entries.length === 0 || entries.every((entry) => entry === ".git");
}

function copyDirectoryContents(source, destination) {
	for (const entry of readdirSync(source, { withFileTypes: true })) {
		if (entry.name === ".git" || entry.name === "deepreview.template.yml") continue;
		const from = join(source, entry.name);
		const to = join(destination, entry.name);
		cpSync(from, to, { recursive: true, force: true, errorOnExist: false });
	}
}

function replacePath(destination, source) {
	rmSync(destination, { recursive: true, force: true });
	cpSync(source, destination, { recursive: true, force: true, errorOnExist: false });
}

function ensureGitRepo(path) {
	if (existsSync(join(path, ".git"))) return;
	const result = run("git", ["-C", path, "init", "-b", "main"], { allowFailure: true });
	if (result.status !== 0) run("git", ["-C", path, "init"]);
}
