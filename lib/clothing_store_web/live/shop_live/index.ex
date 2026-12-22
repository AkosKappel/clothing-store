defmodule ClothingStoreWeb.ShopLive.Index do
  @moduledoc """
  The public storefront: the same catalogue as the dashboard, without a login and
  read-only. A manager's edits, sales and deliveries appear here as they happen.
  """
  use ClothingStoreWeb, :live_view

  import ClothingStoreWeb.ShopComponents

  alias ClothingStore.Products
  alias ClothingStoreWeb.ProductHTML

  @filters ~w(q category sort)
  # how long a changed product stays highlighted (matches .live-highlight)
  @highlight_ms 2_500

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(ClothingStore.PubSub, "products")

    {:ok,
     assign(socket,
       page_title: gettext("Shop"),
       meta_description:
         gettext(
           "The storefront of a demo clothing store, updated live from its manager dashboard. Nothing is sold."
         ),
       highlighted: MapSet.new()
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = params |> ProductHTML.filter_params() |> Map.take(@filters)
    {:noreply, socket |> assign(:filters, filters) |> load()}
  end

  @impl true
  def handle_event("filter", params, socket) do
    params =
      params
      |> Map.take(@filters)
      |> Map.reject(fn {_key, value} -> value in ["", "All", "newest"] end)

    {:noreply, push_patch(socket, to: ~p"/shop?#{params}", replace: true)}
  end

  @impl true
  def handle_info({:unhighlight, id}, socket),
    do: {:noreply, update(socket, :highlighted, &MapSet.delete(&1, id))}

  def handle_info({event, product}, socket) when event in [:product_created, :product_updated] do
    Process.send_after(self(), {:unhighlight, product.id}, @highlight_ms)
    {:noreply, socket |> update(:highlighted, &MapSet.put(&1, product.id)) |> load()}
  end

  # deletes, imports and the nightly reset
  def handle_info(_event, socket), do: {:noreply, load(socket)}

  # the catalogue is capped at 200 products, so it is simply read again
  defp load(socket) do
    assign(socket,
      products: Products.list_products(socket.assigns.filters),
      categories: Products.list_categories()
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="mb-8 max-w-2xl">
      <h1 class="font-display text-3xl font-bold text-gray-900 sm:text-4xl">
        {gettext("The collection")}
      </h1>
      <p class="mt-3 text-gray-600">
        {gettext(
          "This is what customers see. Prices and stock change here the moment someone edits them in the dashboard. It's a demo, so nothing is for sale."
        )}
      </p>
    </div>

    <.form
      for={%{}}
      id="shop-filter"
      action={~p"/shop"}
      method="get"
      phx-change="filter"
      phx-submit="filter"
      class="mb-6 grid gap-3 sm:grid-cols-[minmax(0,2fr)_minmax(0,1fr)_minmax(0,1fr)]"
    >
      <.input
        id="shop-q"
        name="q"
        type="search"
        value={@filters["q"]}
        label={gettext("Search")}
        maxlength="100"
        phx-debounce="250"
      />
      <.input
        id="shop-category"
        name="category"
        type="select"
        value={@filters["category"]}
        label={gettext("Category")}
        options={for c <- @categories, do: {if(c == "All", do: gettext("All"), else: c), c}}
      />
      <.input
        id="shop-sort"
        name="sort"
        type="select"
        value={@filters["sort"]}
        label={gettext("Sort by")}
        options={[
          {gettext("Newest first"), "newest"},
          {gettext("Price: low to high"), "price_asc"},
          {gettext("Price: high to low"), "price_desc"}
        ]}
      />
    </.form>

    <p class="mb-4 text-sm text-gray-600" role="status">
      {ngettext("1 product", "%{count} products", length(@products))}
    </p>

    <ul id="shop-products" class="grid grid-cols-2 gap-x-4 gap-y-8 md:grid-cols-3 lg:grid-cols-4">
      <li :for={product <- @products} :key={product.id} id={"shop-product-#{product.id}"}>
        <.link
          navigate={~p"/shop/#{product}"}
          class={[
            "group block rounded-lg focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-red-600",
            product.id in @highlighted && "live-highlight"
          ]}
        >
          <img
            src={product.photo}
            alt=""
            loading="lazy"
            class={[
              "aspect-4/5 w-full rounded-lg bg-gray-100 object-cover",
              product.stock == 0 && "opacity-60 grayscale"
            ]}
          />
          <h2 class="mt-3 font-medium text-gray-900 group-hover:text-red-700 group-hover:underline">
            {product.title}
          </h2>
          <.price product={product} class="mt-1 justify-start" />
          <p><.availability stock={product.stock} /></p>
        </.link>
      </li>
    </ul>

    <.empty_state
      :if={@products == []}
      icon="hero-magnifying-glass"
      title={gettext("Nothing matches your search")}
    >
      <:actions>
        <.button patch={~p"/shop"} variant="secondary">{gettext("Show everything")}</.button>
      </:actions>
    </.empty_state>
    """
  end
end
