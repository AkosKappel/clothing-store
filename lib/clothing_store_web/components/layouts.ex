defmodule ClothingStoreWeb.Layouts do
  @moduledoc """
  This module holds different layouts used by your application.

  See the `layouts` directory for all templates available.
  The "root" layout is a skeleton rendered as part of the
  application router. The "app" layout is set as the default
  layout on both `use ClothingStoreWeb, :controller` and
  `use ClothingStoreWeb, :live_view`.
  """
  use ClothingStoreWeb, :html

  alias Plug.Conn.Query

  embed_templates "layouts/*"

  @doc "A main navigation link, highlighted when `current_path` is its page or below it."
  attr :href, :string, required: true
  attr :current_path, :string, required: true
  attr :icon, :string, required: true
  slot :inner_block, required: true

  def nav_link(assigns) do
    assigns = assign(assigns, :active, active?(assigns.href, assigns.current_path))

    ~H"""
    <li>
      <.link
        navigate={@href}
        aria-current={@active && "page"}
        class={[
          "flex items-center gap-2 rounded-md px-3 py-2 text-sm font-semibold whitespace-nowrap transition-colors",
          "focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-white",
          if(@active,
            do: "bg-ink-900 text-red-400",
            else: "text-ink-200 hover:bg-ink-700 hover:text-white"
          )
        ]}
      >
        <.icon name={@icon} class="size-5 opacity-80 lg:hidden" />
        {render_slot(@inner_block)}
      </.link>
    </li>
    """
  end

  @doc "The button that cycles the theme: system, light, dark. `app.js` drives it."
  attr :class, :string, required: true

  def theme_toggle(assigns) do
    ~H"""
    <button
      id="theme-toggle"
      type="button"
      class={@class}
      aria-label={gettext("Theme: follows the system")}
      title={gettext("Theme: follows the system")}
      data-label-system={gettext("Theme: follows the system")}
      data-label-light={gettext("Theme: light")}
      data-label-dark={gettext("Theme: dark")}
    >
      <.icon name="hero-computer-desktop" class="size-5 opacity-80" data-theme-icon="system" />
      <.icon name="hero-sun" class="hidden size-5 opacity-80" data-theme-icon="light" />
      <.icon name="hero-moon" class="hidden size-5 opacity-80" data-theme-icon="dark" />
      <span class="lg:sr-only">{gettext("Theme")}</span>
    </button>
    """
  end

  @doc "Links to the same page, with its filters, in each language."
  attr :query, :string, required: true, doc: "the page's query string, or nil"
  attr :link_class, :string, required: true, doc: "the colours of the links"

  def language_links(assigns) do
    ~H"""
    <div
      id="language"
      class="flex items-center gap-1"
      role="group"
      aria-label={gettext("Language")}
    >
      <a
        :for={{locale, name} <- [{"en", "English"}, {"de", "Deutsch"}, {"sk", "Slovenčina"}]}
        href={"?" <> locale_query(@query, locale)}
        hreflang={locale}
        lang={locale}
        title={name}
        aria-current={locale == Gettext.get_locale(ClothingStoreWeb.Gettext) && "true"}
        class={[
          "rounded-md px-1.5 py-0.5 text-xs font-semibold uppercase focus-visible:outline-2 focus-visible:outline-offset-2",
          @link_class
        ]}
      >
        {locale}
      </a>
    </div>
    """
  end

  defp locale_query(query, locale),
    do:
      (query || "")
      |> Query.decode()
      |> Map.put("locale", locale)
      |> Query.encode()

  @doc """
  Explains the demo on the first visit, decided server-side from the
  `welcome_seen` cookie so the page never flashes it. `app.js` opens it and sets
  the cookie when it closes; the header and footer reopen it. It lives in the
  root layout, outside the LiveView, so live updates never touch it.
  """
  attr :open_on_load, :boolean, required: true
  attr :logged_in, :boolean, required: true

  def welcome_dialog(assigns) do
    assigns = assign(assigns, :reset, ClothingStore.Demo.reset_settings())

    ~H"""
    <dialog
      id="welcome"
      data-open-on-load={@open_on_load}
      aria-labelledby="welcome-title"
      closedby="any"
      class={[
        "m-auto w-[calc(100%-2rem)] max-w-lg rounded-xl bg-surface p-0 text-left shadow-2xl backdrop:bg-black/60",
        "motion-safe:transition-[opacity,scale] motion-safe:duration-200 motion-safe:starting:open:scale-95 motion-safe:starting:open:opacity-0"
      ]}
    >
      <div class="flex items-center justify-between gap-4 bg-ink-800 px-6 py-4">
        <div class="flex items-center gap-2">
          <img src={~p"/images/logo.svg"} width="32" height="32" alt="" />
          <span class="font-display text-lg font-bold text-red-400 italic">Modern Fashion Store</span>
        </div>
        <form method="dialog">
          <button
            class="rounded-md p-1 text-ink-300 hover:bg-ink-700 hover:text-white focus-visible:outline-2 focus-visible:outline-white"
            aria-label={gettext("Close")}
            title={gettext("Close")}
          >
            <.icon name="hero-x-mark" />
          </button>
        </form>
      </div>

      <div class="px-6 py-6">
        <h2 id="welcome-title" class="font-display text-2xl font-bold text-gray-900">
          {gettext("Welcome to the demo")}
        </h2>
        <p class="mt-2 text-gray-600">
          {gettext(
            "This is a manager dashboard for a clothing store, built as a portfolio project with Elixir and Phoenix LiveView. Everything here is sample data, so go ahead and try:"
          )}
        </p>
        <ul class="mt-4 space-y-2.5 text-sm text-gray-700">
          <li
            :for={
              {icon, text} <- [
                {"hero-pencil-square", gettext("Add, edit and delete products")},
                {"hero-funnel", gettext("Filter the inventory by category, price, stock and tags")},
                {"hero-bolt",
                 gettext("Open the shop in a second window and watch your edits appear there live")},
                {"hero-truck", gettext("Order new stock and book the delivery")},
                {"hero-chart-bar", gettext("Check the transactions and the bestsellers")}
              ]
            }
            class="flex gap-3"
          >
            <.icon name={icon} class="size-5 shrink-0 text-red-600" />
            {text}
          </li>
        </ul>
        <p class="mt-5 flex gap-2 rounded-md bg-amber-50 p-3 text-sm text-amber-900 ring-1 ring-amber-600/20">
          <.icon name="hero-arrow-path-mini" class="size-5 shrink-0 text-amber-600" />
          {gettext("All data resets every night at %{time} (%{timezone}).",
            time: Calendar.strftime(@reset.time, "%H:%M"),
            timezone: @reset.timezone
          )}
        </p>
      </div>

      <div class="flex flex-wrap justify-end gap-3 border-t border-gray-100 bg-gray-50 px-6 py-4">
        <.button href={~p"/about"} variant="secondary">{gettext("About the project")}</.button>
        <.form :if={!@logged_in} for={%{}} action={~p"/users/demo_log_in"} method="post">
          <.button type="submit" icon="hero-play">{gettext("Try the demo")}</.button>
        </.form>
        <form :if={@logged_in} method="dialog">
          <.button icon="hero-arrow-right">{gettext("Start exploring")}</.button>
        </form>
      </div>
    </dialog>
    """
  end

  @doc """
  Ctrl+K / Cmd+K jump list for logged-in visitors: type to filter the pages, or
  press Enter on the last entry to search the inventory. `app.js` drives it; it
  lives in the root layout, so LiveView navigation never replaces it.
  """
  def command_palette(assigns) do
    assigns =
      assign(assigns, :pages, [
        {gettext("Dashboard"), ~p"/", "hero-squares-2x2"},
        {gettext("Inventory"), ~p"/products", "hero-cube"},
        {gettext("New product"), ~p"/products/new", "hero-plus"},
        {gettext("Import products"), ~p"/products/import", "hero-arrow-up-tray"},
        {gettext("Low stock"), ~p"/products?low_stock=true&sort=stock_asc",
         "hero-exclamation-triangle"},
        {gettext("Transactions"), ~p"/transactions", "hero-banknotes"},
        {gettext("Purchase orders"), ~p"/purchase_orders", "hero-truck"},
        {gettext("Order new stock"), ~p"/purchase_orders/new", "hero-clipboard-document-list"},
        {gettext("Statistics"), ~p"/statistics", "hero-chart-bar"},
        {gettext("Activity"), ~p"/activity", "hero-bolt"},
        {gettext("System status"), ~p"/system", "hero-cpu-chip"},
        {gettext("Settings"), ~p"/users/settings", "hero-cog-6-tooth"},
        {gettext("Shop"), ~p"/shop", "hero-shopping-bag"},
        {gettext("About"), ~p"/about", "hero-information-circle"}
      ])

    ~H"""
    <dialog
      id="command-palette"
      aria-label={gettext("Jump to a page")}
      closedby="any"
      class="mx-auto mt-[12vh] w-[calc(100%-2rem)] max-w-lg rounded-xl bg-surface p-0 shadow-2xl backdrop:bg-black/50"
    >
      <form action={~p"/products"} method="get" class="border-b border-gray-200">
        <label class="flex items-center gap-3 px-4">
          <.icon name="hero-magnifying-glass" class="size-5 text-gray-400" />
          <span class="sr-only">{gettext("Page or product")}</span>
          <input
            id="command-palette-input"
            name="q"
            type="search"
            autocomplete="off"
            placeholder={gettext("Jump to a page or search products")}
            role="combobox"
            aria-controls="command-palette-list"
            aria-expanded="true"
            class="w-full border-0 py-4 text-gray-900 placeholder:text-gray-400 focus:ring-0"
          />
        </label>
      </form>
      <ul id="command-palette-list" role="listbox" class="max-h-80 overflow-y-auto p-2">
        <li
          :for={{{label, path, icon}, index} <- Enum.with_index(@pages)}
          role="presentation"
          data-palette-item={String.downcase(label)}
        >
          <.link
            id={"palette-option-#{index}"}
            role="option"
            navigate={path}
            tabindex="-1"
            class="flex items-center gap-3 rounded-md px-3 py-2 text-sm text-gray-800 hover:bg-gray-100 aria-selected:bg-red-50 aria-selected:text-red-800"
          >
            <.icon name={icon} class="size-5 text-gray-500" /> {label}
          </.link>
        </li>
        <li role="presentation" data-palette-search>
          <%!-- app.js sets the href to the search for what was typed --%>
          <.link
            id="palette-option-search"
            navigate={~p"/products"}
            role="option"
            tabindex="-1"
            class="flex items-center gap-3 rounded-md px-3 py-2 text-sm text-gray-800 hover:bg-gray-100 aria-selected:bg-red-50 aria-selected:text-red-800"
          >
            <.icon name="hero-magnifying-glass" class="size-5 text-gray-500" />
            <span>{gettext("Search products for")} “<span data-palette-query></span>”</span>
          </.link>
        </li>
      </ul>
      <p class="border-t border-gray-100 px-4 py-2 text-xs text-gray-500">
        <kbd>↑</kbd> <kbd>↓</kbd> {gettext("to move,")} <kbd>Enter</kbd> {gettext("to open,")}
        <kbd>Esc</kbd> {gettext("to close")}
      </p>
    </dialog>
    """
  end

  @doc "Site footer: what the demo is, links (empty `DEMO_*` links are left out), stack and author."
  def site_footer(assigns) do
    assigns =
      assign(assigns,
        links: ClothingStore.Demo.links(),
        author: ClothingStore.Demo.author(),
        reset: ClothingStore.Demo.reset_settings()
      )

    ~H"""
    <footer class="mt-16 bg-ink-800 print:hidden text-sm text-ink-300">
      <div class="mx-auto grid max-w-7xl gap-10 px-4 py-12 sm:px-6 md:grid-cols-3 lg:px-8">
        <div>
          <a href="/" class="flex items-center gap-2">
            <img src={~p"/images/logo.svg"} width="32" height="32" alt="" />
            <span class="font-display text-lg font-bold text-red-400 italic">
              Modern Fashion Store
            </span>
          </a>
          <p class="mt-4 max-w-xs leading-relaxed">
            {gettext(
              "A manager dashboard for a clothing store, built as a portfolio demo. Everything is sample data and resets every night at %{time} (%{timezone}).",
              time: Calendar.strftime(@reset.time, "%H:%M"),
              timezone: @reset.timezone
            )}
          </p>
        </div>

        <nav aria-labelledby="footer-links">
          <h2 id="footer-links" class="font-semibold text-white">{gettext("Project")}</h2>
          <ul class="mt-4 space-y-2">
            <li>
              <.link href={~p"/about"} class="hover:text-white hover:underline">
                {gettext("About this project")}
              </.link>
            </li>
            <li>
              <button
                type="button"
                commandfor="welcome"
                command="show-modal"
                class="hover:text-white hover:underline"
              >
                {gettext("What can I try here?")}
              </button>
            </li>
            <li>
              <.link href={~p"/shop"} class="hover:text-white hover:underline">
                {gettext("Shop")}
              </.link>
            </li>
            <li>
              <.link href={~p"/system"} class="hover:text-white hover:underline">
                {gettext("System status")}
              </.link>
            </li>
            <li>
              <.link href={~p"/privacy"} class="hover:text-white hover:underline">{gettext("Privacy")}</.link>
            </li>
            <li>
              <.link href={~p"/terms"} class="hover:text-white hover:underline">{gettext(
                "Terms of use"
              )}</.link>
            </li>
            <li :for={{key, url} <- @links}>
              <a
                href={url}
                target="_blank"
                rel="noopener noreferrer"
                class="inline-flex items-center gap-1 hover:text-white hover:underline"
              >
                {ClothingStoreWeb.PageHTML.link_label(key)}
                <.icon name="hero-arrow-top-right-on-square-mini" class="size-4 opacity-70" />
              </a>
            </li>
          </ul>
        </nav>

        <div>
          <h2 class="font-semibold text-white">{gettext("Built with")}</h2>
          <ul class="mt-4 flex flex-wrap gap-2">
            <li
              :for={tech <- ["Elixir", "Phoenix LiveView", "PostgreSQL", "Tailwind CSS", "Docker"]}
              class="rounded-full px-3 py-1 whitespace-nowrap text-xs font-medium text-ink-200 ring-1 ring-ink-600 ring-inset"
            >
              {tech}
            </li>
          </ul>
        </div>
      </div>
      <div class="border-t border-ink-700">
        <p class="mx-auto max-w-7xl px-4 py-5 text-ink-400 sm:px-6 lg:px-8">
          &copy; {Date.utc_today().year} {@author}. {gettext(
            "Product photos from Pexels and StockSnap."
          )}
        </p>
      </div>
    </footer>
    """
  end

  @doc """
  The `<html>` class for the `theme` cookie set by the theme toggle: `dark`,
  `light`, or none to follow the system setting. Rendered by the server, so a
  page never flashes in the wrong theme.
  """
  def theme_class(theme) when theme in ["dark", "light"], do: theme
  def theme_class(_theme), do: nil

  @doc """
  The `color-scheme` meta for the same cookie. The browser paints the page
  background from it before the stylesheet loads, so a page load in dark mode
  doesn't flash white.
  """
  def color_scheme(theme) when theme in ["dark", "light"], do: theme
  def color_scheme(_theme), do: "light dark"

  @doc "The page's `meta_description` assign, or a summary of the demo for link previews."
  def meta_description(assigns) do
    assigns[:meta_description] ||
      gettext(
        "A Phoenix LiveView manager dashboard for a clothing store: inventory, sales statistics and live updates. A portfolio demo with sample data."
      )
  end

  @doc "Whether this is a page of the storefront, where the dashboard's welcome would be in the way."
  def shop?(conn), do: match?(["shop" | _], conn.path_info)

  defp active?("/", current_path), do: current_path == "/"
  defp active?(href, current_path), do: String.starts_with?(current_path, href)
end
