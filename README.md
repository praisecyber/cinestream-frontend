# CineStream Flutter frontend

## Deploy on Vercel

This repository is a Flutter project, not a prebuilt static site. The included `vercel.json` and `vercel-build.sh` download the Flutter SDK, build the web app, and publish `build/web` so Vercel does not serve a 404 for the repository source tree.

1. Deploy the Node.js backend separately and confirm its `/health` endpoint reports `"database":"connected"`.
2. In Vercel, import `praisecyber/cinestream-frontend`. Set the **Root Directory** to `./` (the repository root) and use the `main` branch.
3. To enable API calls, add `API_BASE_URL` under Vercel project environment variables for **Production**, **Preview**, and **Development**. Set it to the deployed backend origin, for example `https://your-api.example.com` (no trailing slash). It must use HTTPS. The web page can still build without this setting, but API calls will use the local default and won't reach the deployed backend.
4. Redeploy after saving the environment variable. The deployment build installs Flutter `3.50.3` and publishes `build/web`; Vercel rewrites app routes to Flutter's `index.html`.

Do not set the Vercel output directory to the source `web/` folder; Flutter must first compile it. Do not put MongoDB credentials, `JWT_SECRET`, or `ADMIN_KEY` in Vercel. Those belong only in the backend host's environment settings.

## Publish the Android download

The landing page's **Download for Android** button points to the latest GitHub release APK. Push a version tag such as `v1.0.1` to trigger the Android release workflow. It builds the app with the production API URL and attaches `cinestream.apk` to the GitHub release. The download link works after that workflow succeeds.

## Local development

```powershell
flutter pub get
flutter run -d chrome
```

The default local web API is `http://localhost:3000`. To use another backend locally, pass `--dart-define=API_BASE_URL=https://your-api.example.com`.
