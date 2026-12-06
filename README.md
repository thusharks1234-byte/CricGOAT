# CricGOAT

CricGOAT is a private, real-time multiplayer cricket auction game. The product requirements and phase plan are in [CricGOAT_PRD.md](./CricGOAT_PRD.md).

## Local development

1. Install dependencies with `npm install`.
2. Copy `.env.example` to `.env.local` and add the Supabase project publishable key.
3. Run `npm run dev`.

The browser app uses only `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY`. Never put a Supabase secret or service-role key in a `VITE_` variable.

## Authentication setup

- In Supabase Auth, allow the local development URL and the deployed Vercel URL as redirect destinations.
- Configure the Google OAuth provider with credentials from the app owner’s Google Cloud project.
- Email sign-in uses Supabase passwordless email links.

## Commands

- `npm run typecheck` — TypeScript project check
- `npm run lint` — ESLint
- `npm run build` — TypeScript check and production Vite build

Database changes live in `supabase/migrations`. The frontend is deployed to Vercel; Supabase is the only backend.
