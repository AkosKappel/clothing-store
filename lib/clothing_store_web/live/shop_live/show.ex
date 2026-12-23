defmodule ClothingStoreWeb.ShopLive.Show do
  @moduledoc "One product in the public storefront, kept up to date live."
  use ClothingStoreWeb, :live_view

  import ClothingStoreWeb.ShopComponents

  alias ClothingStore.Products

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(ClothingStore.PubSub, "products")

    {:ok, assign_product(socket, Products.get_product!(id))}
  end

  @impl true
  def handle_info({_event, %{id: id}}, %{assigns: %{product: %{id: id}}} = socket),
    do: {:noreply, reload(socket)}

  def handle_info({:products_saved, products}, socket) do
    if Enum.any?(products, &(&1.id == socket.assigns.product.id)),
      do: {:noreply, reload(socket)},
      else: {:noreply, socket}
  end

  def handle_info(:demo_reset, socket), do: {:noreply, reload(socket)}
  def handle_info(_event, socket), do: {:noreply, socket}

  defp reload(socket) do
    case Products.get_product(socket.assigns.product.id) do
      nil ->
        socket
        |> put_flash(
          :info,
          gettext("%{title} is no longer available.", title: socket.assigns.product.title)
        )
        |> push_navigate(to: ~p"/shop")

      product ->
        assign_product(socket, product)
    end
  end

  defp assign_product(socket, product),
    do:
      assign(socket,
        page_title: product.title,
        meta_description: String.slice(product.description, 0, 160),
        product: product
      )

  @impl true
  def render(assigns) do
    ~H"""
    <.back navigate={~p"/shop"}>{gettext("The collection")}</.back>
    <article class="mt-4 grid gap-8 md:grid-cols-2 lg:gap-14">
      <img
        src={@product.photo}
        alt={@product.title}
        class="aspect-4/5 w-full rounded-lg bg-gray-100 object-cover"
      />
      <div>
        <p class="text-sm text-gray-600">{@product.category}</p>
        <h1 class="mt-1 font-display text-3xl font-bold text-gray-900">{@product.title}</h1>
        <.price product={@product} class="mt-4 justify-start text-2xl" />
        <p id="availability" class="mt-1" aria-live="polite">
          <.availability stock={@product.stock} />
        </p>
        <p class="mt-6 max-w-prose whitespace-pre-line text-gray-700">{@product.description}</p>

        <section :if={@product.variants != []} class="mt-8" aria-labelledby="sizes-title">
          <h2 id="sizes-title" class="font-semibold text-gray-900">{gettext("Sizes")}</h2>
          <ul class="mt-3 flex flex-wrap gap-2">
            <li
              :for={variant <- @product.variants}
              class="min-w-20 rounded-md bg-surface px-3 py-2 text-center ring-1 ring-gray-200 ring-inset"
            >
              <span class={["block font-semibold", variant.stock == 0 && "text-gray-500 line-through"]}>
                {variant.size} {variant.colour}
              </span>
              <.availability stock={variant.stock} />
            </li>
          </ul>
        </section>
      </div>
    </article>
    """
  end
end
