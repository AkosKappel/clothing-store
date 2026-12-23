defmodule ClothingStoreWeb.ProductLive.Show do
  @moduledoc """
  One product: details, stock per size, the sales forecast, the QR label and the
  edit history. Edits, sales and restocks by anyone show up live; if someone
  deletes the product, the visitor is sent back to the inventory.
  """
  use ClothingStoreWeb, :live_view

  alias ClothingStore.{Products, Purchasing, Transactions}
  alias ClothingStoreWeb.ProductHTML

  # sales window for the stock forecast
  @forecast_days 30

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(ClothingStore.PubSub, "products")
      Phoenix.PubSub.subscribe(ClothingStore.PubSub, "purchase_orders")
    end

    {:ok, load(socket, Products.get_product!(id))}
  end

  @impl true
  def handle_info(
        {:product_deleted, %{id: id} = product},
        %{assigns: %{product: %{id: id}}} = socket
      ) do
    {:noreply,
     socket
     |> put_flash(:info, gettext("%{title} was deleted.", title: product.title))
     |> push_navigate(to: ~p"/")}
  end

  def handle_info({:product_updated, %{id: id}}, %{assigns: %{product: %{id: id}}} = socket),
    do: {:noreply, reload(socket)}

  def handle_info({:products_saved, products}, %{assigns: %{product: %{id: id}}} = socket) do
    if Enum.any?(products, &(&1.id == id)),
      do: {:noreply, reload(socket)},
      else: {:noreply, socket}
  end

  def handle_info(:purchase_orders_changed, socket),
    do: {:noreply, assign(socket, forecast(socket.assigns.product))}

  # other products, and the nightly reset (which reconnects every LiveView anyway)
  def handle_info(_event, socket), do: {:noreply, socket}

  @impl true
  def render(assigns), do: ProductHTML.show(assigns)

  # deleted since: its own message is on the way
  defp reload(socket) do
    case Products.get_product(socket.assigns.product.id) do
      nil -> socket
      product -> load(socket, product)
    end
  end

  defp load(socket, product) do
    versions = Products.History.list_versions(product.id)

    socket
    |> assign(
      page_title: product.title,
      product: product,
      versions: versions,
      price_history: Products.History.price_history(versions)
    )
    |> assign(forecast(product))
  end

  @doc """
  Recent sales of `product` and what they mean for its stock, as assigns for the
  forecast on the product page and in the inventory drawer.
  """
  def forecast(product) do
    daily = Transactions.daily_units(product.id, @forecast_days)
    sold = daily |> Enum.map(&elem(&1, 1)) |> Enum.sum()
    incoming = Map.get(Purchasing.incoming(), product.id, 0)

    %{
      forecast_days: @forecast_days,
      daily: daily,
      sold: sold,
      days_left: Transactions.days_of_stock_left(product.stock, sold, @forecast_days),
      incoming: incoming,
      reorder: Transactions.reorder_quantity(product.stock + incoming, sold)
    }
  end
end
