#!/usr/bin/env node
import { existsSync, readdirSync, statSync } from "node:fs";
import { join, resolve } from "node:path";

const args = parseArgs(process.argv.slice(2));
const target = resolve(args.target ?? process.cwd());
const issues = [];

function issue(kind, path, detail = "") {
	issues.push({ kind, path, detail });
	const suffix = detail ? ` ${detail}` : "";
	console.log(`${kind}: ${path}${suffix}`);
}

function present(path) {
	return existsSync(join(target, path));
}

function requireFile(path) {
	if (!present(path) || !statSync(join(target, path)).isFile()) issue("MISSING", path);
}

function listFiles(dir) {
	const root = join(target, dir);
	if (!existsSync(root)) return [];
	const out = [];
	for (const entry of readdirSync(root, { withFileTypes: true })) {
		const rel = join(dir, entry.name);
		if (entry.isDirectory()) out.push(...listFiles(rel));
		else if (entry.isFile()) out.push(rel);
	}
	return out;
}

function hasMatchingRequirement() {
	const dir = join(target, "docs", "requirements");
	if (!existsSync(dir)) return false;
	return readdirSync(dir).some((name) =>
		/^([A-Z][A-Z0-9]*-)?REQ-[0-9]{3}-[a-z0-9]+(-[a-z0-9]+)*\.md$/.test(name),
	);
}

function checkRequirementsLayout() {
	const dir = join(target, "docs", "requirements");
	if (!existsSync(dir)) {
		issue("MISSING-DIR", "docs/requirements");
		return;
	}
	for (const entry of readdirSync(dir, { withFileTypes: true })) {
		const rel = join("docs", "requirements", entry.name);
		if (entry.isDirectory()) issue("MISPLACED", rel, "requirements must be flat");
		if (entry.isFile()) {
			if (entry.name === "README.md" || entry.name === "index.md") continue;
			if (!/^([A-Z][A-Z0-9]*-)?REQ-[0-9]{3}-[a-z0-9]+(-[a-z0-9]+)*\.md$/.test(entry.name)) {
				issue("BAD-NAME", rel, "expected [PREFIX-]REQ-NNN-topic.md");
			}
		}
	}
	for (const rel of listFiles("docs/requirements")) {
		const nested = rel.split(/[\\/]/).length > 3;
		if (nested)
			issue("NESTED-FILE", rel, "requirements must live directly under docs/requirements");
	}
	if (!hasMatchingRequirement()) issue("MISSING-GLOB", "docs/requirements/*REQ-*.md");
}

function checkGovernanceBaseline() {
	for (const file of [
		"README.md",
		"AGENTS.md",
		"CONTRIBUTING.md",
		"docs/mission.md",
		"docs/architecture.md",
		".deepreview",
		".deepwork/schemas/mission/deepschema.yml",
		".deepwork/schemas/requirements_file/deepschema.yml",
		".deepwork/schemas/contributing/deepschema.yml",
		".deepwork/schemas/agents_md/deepschema.yml",
		".deepwork/schemas/readme/deepschema.yml",
		".deepwork/schemas/architecture/deepschema.yml",
		".deepwork/schemas/skill/deepschema.yml",
	]) {
		requireFile(file);
	}
	checkRequirementsLayout();
}

function parseArgs(argv) {
	const parsed = {};
	for (let i = 0; i < argv.length; i += 1) {
		const arg = argv[i];
		if (arg === "--target") parsed.target = argv[++i];
		else if (arg === "--help" || arg === "-h") {
			console.log("Usage: check-governance.mjs [--target <repo-root>]");
			process.exit(0);
		}
	}
	return parsed;
}

checkGovernanceBaseline();

if (issues.length > 0) {
	console.error(`Project governance check failed for ${target}: ${issues.length} issue(s).`);
	process.exit(1);
}

console.log(`Project governance check passed for ${target}.`);
