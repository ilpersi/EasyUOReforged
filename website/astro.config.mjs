// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import { satteri } from '@astrojs/markdown-satteri';
import starlightLinksValidator from 'starlight-links-validator';
import { SITE, BASE, REPO } from './src/reference.mjs';
import { referenceSidebar, folderGroup } from './src/sidebar.mjs';
import { euoGrammar } from './src/euo-grammar.mjs';
import { fileURLToPath } from 'node:url';
import { writeSite } from '../tools/docs/gen-agent-pack.mjs';

// The agent pack: the pages as plain markdown for AI agents, written into the built site as
// /agent/..., /llms.txt and /llms-full.txt (docs/agent-support.md). The same generator fills the
// agent/ folder of a release zip.
const agentPack = {
	name: 'agent-pack',
	hooks: {
		/** @param {{ dir: URL, logger: { info: (message: string) => void } }} options */
		'astro:build:done': ({ dir, logger }) => {
			const pack = writeSite(fileURLToPath(dir));
			logger.info(`${pack.version}: ${pack.files.size} files under /agent/, plus llms.txt and llms-full.txt`);
		},
	},
};

// Pages link to each other root-relative ("/variables/findid/"); this puts the deploy base
// (BASE in src/reference.mjs, empty while the site is served at the root of its domain) in front at
// build time, so no page has to spell it out. It runs as an mdast plugin, before the links validator
// (a hast plugin) sees the links.
const baseLinks = {
	name: 'base-links',
	/** @param {{ url: string }} node @param {any} ctx */
	link(node, ctx) {
		const url = node.url;
		if (url.startsWith('/') && !url.startsWith('//') && !url.startsWith(`${BASE}/`))
			ctx.setProperty(node, 'url', `${BASE}${url}`);
	},
};

export default defineConfig({
	site: SITE,
	base: BASE || '/',
	trailingSlash: 'always',
	// Pages that moved: the old address answers with a page that sends the browser on, so bookmarks
	// and links from elsewhere keep working. Astro puts the base in front of the old address but not of
	// the new one, so the new one spells it out.
	redirects: {
		'/guides/sql-or-persistent-variables': `${BASE}/guides/persistence/`,
	},
	// Node resolves "localhost" to the IPv6 loopback only, which some browsers don't try;
	// an explicit IPv4 address works everywhere.
	server: { host: '127.0.0.1', port: 4321 },
	markdown: {
		processor: satteri({ mdastPlugins: [baseLinks] }),
	},
	integrations: [
		starlight({
			title: 'EasyUO Reforged',
			description:
				'Reference and guides for EasyUO Reforged: every script command, every #variable and the uo.dll API.',
			favicon: '/favicon.ico',
			// The same Discord channel as the app's toolbar button and the README's badge.
			social: [
				{ icon: 'github', label: 'GitHub', href: REPO },
				{ icon: 'discord', label: 'Discord', href: 'https://discord.com/channels/1302456481903284255/1550342103756836904' },
			],
			editLink: { baseUrl: `${REPO}/edit/main/website/` },
			lastUpdated: true,
			customCss: ['./src/styles/custom.css'],
			components: {
				PageTitle: './src/components/PageTitle.astro',
				MarkdownContent: './src/components/MarkdownContent.astro',
			},
			expressiveCode: {
				shiki: { langs: [euoGrammar()] },
			},
			plugins: [starlightLinksValidator()],
			sidebar: [
				...folderGroup('Get started', 'guide'),
				...folderGroup('Language', 'language'),
				...referenceSidebar(),
				...folderGroup('Guides', 'guides', true),
				...folderGroup('MENU Designer', 'designer'),
				...folderGroup('Reforged', 'reforged'),
				...folderGroup('Developers', 'developers'),
			],
		}),
		agentPack,
	],
});
