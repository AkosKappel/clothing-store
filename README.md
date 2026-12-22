# Modern Fashion Store

A stock dashboard for a clothing shop, with a public storefront that follows it live. Built with Elixir and Phoenix LiveView.

**[Live demo](https://tagline.akoskappel.dev)** (press **Try the demo**, no sign-up) · **[Storefront](https://tagline.akoskappel.dev/shop)** · **[Case study](https://akoskappel.dev/projects/modern-fashion-store)**

![The dashboard and the storefront side by side: a price edited in one is highlighted in both](screenshots/live-storefront.webp)

*Open the dashboard and the shop next to each other and change a price: both update at once, without a reload.*

It is a demo: products, prices and sales are made up, nothing is sold, and the data resets every night.

## Features

- **Live everywhere:** edits, sales and deliveries reach every open page through Phoenix PubSub, with an activity feed and the number of visitors online.
- **Storefront:** a public, read-only shop at `/shop` with search, categories, sale prices and the stock of each size.
- **Purchase orders:** quantities suggested from recent sales, low stock and what is already on the way. Booking a delivery adds it to the stock, once, and shares it out to the emptiest sizes.
- **Inventory:** filters kept in the URL, sizes and colours with their own stock, scheduled discounts, photo upload, CSV import and export, and QR shelf labels.
- **Safe editing:** a save over someone else's change is refused, deletes can be undone, and every product has a history to go back to.
- **Statistics:** revenue per month and category, bestsellers, and a stock forecast for each product.
- **Interface:** English, German and Slovak, light and dark theme, keyboard shortcuts, and layouts for phones.

## Screenshots

| | |
| --- | --- |
| ![Storefront](screenshots/shop.webp) Storefront | ![Dashboard](screenshots/dashboard.webp) Dashboard |
| ![Order form with suggested quantities](screenshots/order-new-stock.webp) Ordering new stock | ![Purchase orders](screenshots/purchase-orders.webp) Purchase orders |
| ![Inventory with filters](screenshots/inventory.webp) Inventory | ![Product page with forecast and QR label](screenshots/product.webp) Product |
| ![Sales statistics](screenshots/statistics.webp) Statistics | |

## Tech stack

- Elixir 1.20 / OTP 29, Phoenix 1.8, Phoenix LiveView 1.2
- PostgreSQL 19 with Ecto
- Tailwind CSS 4 and esbuild, Bandit web server
- Docker (`mix release`), nginx and a Cloudflare Tunnel in production
- GitHub Actions: tests, Credo, Sobelow, Dialyzer, dependency audit and an image scan

## How it works

| Where | What |
| --- | --- |
| [`lib/clothing_store/products.ex`](lib/clothing_store/products.ex) | Catalogue, stock, versions, soft delete and import |
| [`lib/clothing_store/purchasing.ex`](lib/clothing_store/purchasing.ex) | Reorder suggestions, purchase orders and deliveries |
| [`lib/clothing_store/transactions.ex`](lib/clothing_store/transactions.ex) | Sales and the figures built from them |
| [`lib/clothing_store_web/live/`](lib/clothing_store_web/live) | The dashboard pages and the storefront (`shop_live/`) |
| [`lib/clothing_store/demo/`](lib/clothing_store/demo) | Nightly reset and simulated customers |

- **Stock stays correct under concurrent use.** A sale checks and takes the stock in one SQL statement, an order can only be closed once, and edits carry a version number, so an old form can't overwrite newer stock.
- **Pages read, controllers write.** LiveViews subscribe to changes and validate forms. The writes, imports included, are plain POST requests, so nginx can rate-limit them. Only photo uploads travel over the LiveView socket; they are decoded one at a time and capped.
- **The demo is safe to share.** Everyone uses one demo account, logged in on the server so its password never reaches the browser. Its e-mail and password can't be changed, registration is off, and e-mails are only logged. An optional private owner account (`OWNER_EMAIL` / `OWNER_PASSWORD`) can open Phoenix LiveDashboard.

## Running the app

### Locally

1. Install Erlang and Elixir with [mise](https://mise.jdx.dev): `mise install` (versions are pinned in `mise.toml`).
2. Create the configuration: `cp .env.example .env`, fill in `DB_PASSWORD` (and the other database values if you changed them), then `chmod 600 .env`. Locally only the database settings are read from `.env`; `SECRET_KEY_BASE` is not needed. The seeded demo account uses the defaults `admin@eshop.com` / `Qwerty123456` (used by **Try the demo**) unless you export `ADMIN_EMAIL` / `ADMIN_PASSWORD` in your shell.
3. Start PostgreSQL: `docker compose up -d db` (listens on `127.0.0.1:5435` and creates the `tagline`, `tagline_dev` and `tagline_test` databases).
4. Run `mix setup` to install dependencies, create and migrate the database and seed it.
5. Start the server with `mix phx.server` (or `iex -S mix phx.server`) and visit [`localhost:4000`](http://localhost:4000).

Run `mix precommit` before committing: it compiles with warnings as errors, removes unused entries from `mix.lock`, formats the code (rewriting files), runs Credo (`--strict`) and Sobelow (Phoenix security scanner, exceptions explained in `.sobelow-conf`), then the tests.

### With Docker

1. Create `.env` as in step 2 above (`cp .env.example .env`, `chmod 600 .env`) and fill in `DB_PASSWORD` and `ADMIN_PASSWORD`. Also set `SECRET_KEY_BASE` to a random secret, for example the output of `openssl rand -base64 48`; compose refuses to start without all three.
2. Build and start everything:

```
docker compose up -d --build
```

The app is then available at [`127.0.0.1:8081`](http://127.0.0.1:8081) (nginx in front of the app). On first start the app migrates the database and seeds it if it is empty.

### Production

The live demo does not run from a checkout: CI builds the release image on every push to `main`, scans it and publishes it as `ghcr.io/akoskappel/tagline`, and the server runs it from its own folder behind a Cloudflare Tunnel. See [`deploy/`](deploy/README.md).

## Background

The project began as a take-home assignment: a manager dashboard in a stack I hadn't used before. The [About page](https://tagline.akoskappel.dev/about) lists the original tasks and where to find each in the app.

Product photos are from Pexels, StockSnap and the WordPress photo directory.

Author: **Ákos Kappel**
