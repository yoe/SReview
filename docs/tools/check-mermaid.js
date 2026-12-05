#!/usr/bin/env node
/*
 * Extract every fenced Mermaid block from the Markdown documentation and render
 * it with Mermaid CLI. Rendering validates the Mermaid syntax. The script exits
 * nonzero if any diagram fails.
 *
 * Usage:
 *   node docs/tools/check-mermaid.js
 *
 * In CI, use the minlag/mermaid-cli image so Mermaid CLI and Chromium are
 * available without installing anything on the host.
 */

const fs = require("fs");
const os = require("os");
const path = require("path");
const { spawnSync } = require("child_process");

const docsRoot = path.resolve(__dirname, "..");
const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "sreview-mermaid-"));
const failures = [];
let count = 0;

function walk(dir) {
	for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
		const full = path.join(dir, entry.name);
		if (entry.isDirectory()) {
			if (entry.name === "node_modules" || entry.name.startsWith(".")) {
				continue;
			}
			walk(full);
		} else if (entry.isFile() && entry.name.endsWith(".md")) {
			checkFile(full);
		}
	}
}

function checkFile(file) {
	const text = fs.readFileSync(file, "utf8");
	const expression = /```mermaid[^\n]*\n([\s\S]*?)```/g;
	let match;
	let block = 0;

	while ((match = expression.exec(text)) !== null) {
		block++;
		count++;
		const relative = path.relative(docsRoot, file);
		const choiceErrors = validateChoiceNodes(match[1]);
		if (choiceErrors.length > 0) {
			failures.push({ file: relative, block, details: choiceErrors.join("\n") });
			console.error(`FAIL ${relative} block ${block}`);
			for (const error of choiceErrors) {
				console.error(error);
			}
			continue;
		}

		const input = path.join(tempRoot, `diagram-${count}.mmd`);
		const output = path.join(tempRoot, `diagram-${count}.svg`);
		fs.writeFileSync(input, match[1]);

		const args = ["-q"];
		const puppeteerConfig = "/puppeteer-config.json";
		if (fs.existsSync(puppeteerConfig)) {
			args.push("-p", puppeteerConfig);
		}
		args.push("-i", input, "-o", output);

		const result = spawnSync("mmdc", args, {
			encoding: "utf8",
			timeout: 120000,
		});

		if (result.status !== 0) {
			const details = (result.stderr || result.stdout || "").trim();
			failures.push({ file: relative, block, details });
			console.error(`FAIL ${relative} block ${block}`);
			if (details) {
				console.error(details);
			}
		} else {
			console.log(`OK   ${path.relative(docsRoot, file)} block ${block}`);
		}
	}
}

function validateChoiceNodes(source) {
	const errors = [];
	const aliasPattern = /state\s+"([^"]+)"\s+as\s+(\w+)\s+<<choice>>/g;
	let match;
	while ((match = aliasPattern.exec(source)) !== null) {
		errors.push(
			`choice node ${match[2]} uses the aliased form; ` +
			`use "state ${match[2]} <<choice>>" instead`
		);
	}

	const declarationPattern = /state\s+(\w+)\s+<<choice>>/g;
	while ((match = declarationPattern.exec(source)) !== null) {
		const name = match[1];
		const descriptionPattern = new RegExp(`^\\s*${name}\\s*:`, "m");
		if (descriptionPattern.test(source)) {
			errors.push(
				`choice node ${name} must not have a description; ` +
				`a description turns the diamond into a normal state`
			);
		}
	}

	return errors;
}

try {
	walk(docsRoot);

	if (count === 0) {
		console.log("No Mermaid diagrams found.");
	} else {
		console.log(`Checked ${count} Mermaid diagram(s).`);
	}

	if (failures.length > 0) {
		console.error(`${failures.length} Mermaid diagram(s) failed validation.`);
		process.exitCode = 1;
	}
} finally {
	fs.rmSync(tempRoot, { recursive: true, force: true });
}
