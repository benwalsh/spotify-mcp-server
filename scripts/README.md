# Playlist sync

`playlists/playlists.json` lists the tracks each playlist should hold. Whenever it changes on `main`
(or from **Actions → Sync playlists → Run workflow**), `sync-playlists.mjs` adds the missing ones
through the Spotify Web API. It only adds: nothing is removed or reordered, so tracks added by hand
stay. Run it with **dry run** ticked to see what it would add.

The playlists must belong to the Spotify account that signs in below.

## One-time setup

1. **Spotify app.** In the [developer dashboard](https://developer.spotify.com/dashboard), create an app
   (Web API) owned by your Premium account, with the redirect URI `http://127.0.0.1:8888/callback`.
2. **Sign in once, on your own machine.** In this repository:

   ```bash
   cp spotify-config.example.json spotify-config.json   # gitignored
   # put the app's clientId and clientSecret in it; redirectUri http://127.0.0.1:8888/callback
   npm ci
   npm run auth        # opens Spotify; writes accessToken and refreshToken into spotify-config.json
   ```
3. **Secrets.** Straight from the file, so the values never pass through a terminal echo or a chat:

   ```bash
   R=benwalsh/spotify-mcp-server
   jq -r .clientId     spotify-config.json | gh secret set SPOTIFY_CLIENT_ID     -R $R
   jq -r .clientSecret spotify-config.json | gh secret set SPOTIFY_CLIENT_SECRET -R $R
   jq -r .refreshToken spotify-config.json | gh secret set SPOTIFY_REFRESH_TOKEN -R $R
   ```
4. **Actions.** Enable them on the fork if GitHub asks, then run **Sync playlists** once with dry run.

If a run fails with `invalid_grant`, the refresh token was revoked (for example by removing the app's
access in your Spotify account): repeat steps 2 and 3.
