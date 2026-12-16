#!/usr/bin/env node
// Adds to each Spotify playlist in playlists/playlists.json any listed track it does not hold yet.
// It never removes or reorders anything, so tracks added by hand stay.
//
// Needs SPOTIFY_CLIENT_ID, SPOTIFY_CLIENT_SECRET and SPOTIFY_REFRESH_TOKEN (from `npm run auth`,
// see scripts/README.md). DRY_RUN=1 reports what it would add without changing anything.
// Plain Node (20+), no dependencies.

import { appendFileSync, readFileSync } from 'node:fs';

const API = 'https://api.spotify.com/v1';
const file = process.argv[2] ?? 'playlists/playlists.json';
const dryRun = ['1', 'true'].includes(process.env.DRY_RUN ?? '');
const TRACK_URI = /^spotify:track:[A-Za-z0-9]{22}$/;
const PLAYLIST_ID = /^[A-Za-z0-9]{22}$/;

function need(name) {
  const value = process.env[name];
  if (!value) throw new Error(`${name} is not set`);
  return value;
}

async function accessToken() {
  const basic = Buffer.from(
    `${need('SPOTIFY_CLIENT_ID')}:${need('SPOTIFY_CLIENT_SECRET')}`,
  ).toString('base64');
  const response = await fetch('https://accounts.spotify.com/api/token', {
    method: 'POST',
    headers: {
      Authorization: `Basic ${basic}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: new URLSearchParams({
      grant_type: 'refresh_token',
      refresh_token: need('SPOTIFY_REFRESH_TOKEN'),
    }),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Error(
      `Token refresh failed (${response.status} ${body.error ?? ''}). If it says invalid_grant, run npm run auth again and update SPOTIFY_REFRESH_TOKEN.`,
    );
  }
  if (
    body.refresh_token &&
    body.refresh_token !== process.env.SPOTIFY_REFRESH_TOKEN
  ) {
    console.warn(
      '::warning::Spotify issued a new refresh token. The old one usually keeps working; if a later run fails with invalid_grant, run npm run auth again.',
    );
  }
  return body.access_token;
}

async function spotify(token, path, init = {}) {
  for (let attempt = 0; ; attempt++) {
    const response = await fetch(
      path.startsWith('http') ? path : `${API}${path}`,
      {
        ...init,
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
          ...init.headers,
        },
      },
    );
    if (response.status === 429 && attempt < 3) {
      const wait = Number(response.headers.get('retry-after') ?? '2');
      await new Promise((resolve) => setTimeout(resolve, wait * 1000));
      continue;
    }
    const text = await response.text();
    if (!response.ok) {
      throw new Error(
        `${init.method ?? 'GET'} ${path}: ${response.status} ${text.slice(0, 300)}`,
      );
    }
    return text ? JSON.parse(text) : {};
  }
}

async function currentUris(token, id) {
  const uris = new Set();
  let next = `/playlists/${id}/items?limit=100&additional_types=track`;
  while (next) {
    const page = await spotify(token, next);
    for (const entry of page.items ?? []) {
      // The February 2026 API renamed track to item; accept either.
      const uri = (entry.item ?? entry.track)?.uri;
      if (uri) uris.add(uri);
    }
    next = page.next;
  }
  return uris;
}

function load() {
  const { playlists } = JSON.parse(readFileSync(file, 'utf8'));
  if (!Array.isArray(playlists)) throw new Error(`${file}: no playlists array`);
  for (const playlist of playlists) {
    if (!PLAYLIST_ID.test(playlist.id ?? ''))
      throw new Error(`${file}: bad playlist id ${playlist.id}`);
    for (const track of playlist.tracks ?? []) {
      if (!TRACK_URI.test(track.uri ?? '')) {
        throw new Error(
          `${file}: ${playlist.name}: bad track URI ${JSON.stringify(track.uri)}`,
        );
      }
    }
  }
  return playlists;
}

const summary = [];
const playlists = load();
const token = await accessToken();

for (const playlist of playlists) {
  const have = await currentUris(token, playlist.id);
  const seen = new Set();
  const missing = (playlist.tracks ?? []).filter(({ uri }) => {
    if (have.has(uri) || seen.has(uri)) return false;
    seen.add(uri);
    return true;
  });

  if (!dryRun) {
    for (let i = 0; i < missing.length; i += 100) {
      await spotify(token, `/playlists/${playlist.id}/items`, {
        method: 'POST',
        body: JSON.stringify({
          uris: missing.slice(i, i + 100).map(({ uri }) => uri),
        }),
      });
    }
  }

  const verb = dryRun ? 'would add' : 'added';
  console.log(
    `${playlist.name}: ${verb} ${missing.length}, already had ${have.size}`,
  );
  for (const track of missing)
    console.log(`  + ${track.uri} ${track.note ?? ''}`);
  summary.push(
    `### ${playlist.name}\n${verb} ${missing.length}, already had ${have.size}\n` +
      missing.map((track) => `- ${track.note ?? track.uri}`).join('\n'),
  );
}

if (process.env.GITHUB_STEP_SUMMARY) {
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${summary.join('\n\n')}\n`);
}
