defmodule ClothingStoreWeb.PurchaseOrderLive.Index do
  @moduledoc """
  Purchase orders, the open ones first. Orders placed, delivered or cancelled by
  other visitors show up live.
  """
  use ClothingStoreWeb, :live_view

  import ClothingStoreWeb.Helpers

  alias ClothingStore.Purchasing

  @per_page 20

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(ClothingStore.PubSub, "purchase_orders")
      Phoenix.PubSub.subscribe(ClothingStore.PubSub, "products")
    end

    {:ok, assign(socket, page_title: gettext("Purchase orders"), per_page: @per_page)}
  end

  @impl true
  def handle_params(params, _uri, socket),
    do: {:noreply, socket |> assign(:page, parse_page(params["page"])) |> load()}

  # items show product titles and photos, and the nightly reset replaces every order
  @impl true
  def handle_info(_event, socket), do: {:noreply, load(socket)}

  defp load(socket),
    do: assign(socket, :result, Purchasing.page_orders(socket.assigns.page, @per_page))

  @impl true
  def render(assigns) do
    ~H"""
    <.header>
      {gettext("Purchase orders")}
      <:subtitle>
        {gettext("New stock on its way. Booking a delivery adds it to the inventory.")}
      </:subtitle>
      <:actions>
        <.button navigate={~p"/purchase_orders/new"} icon="hero-plus">
          {gettext("Order new stock")}
        </.button>
      </:actions>
    </.header>

    <.table :if={@result.entries != []} id="purchase-orders" rows={@result.entries}>
      <:col :let={order} label={gettext("Order")} class="whitespace-nowrap">
        <span class="font-semibold text-gray-900">#{order.id}</span>
        <time
          class="block text-gray-500 max-lg:inline max-lg:ml-2"
          datetime={DateTime.to_iso8601(order.inserted_at)}
          title={format_date(order.inserted_at)}
        >
          {relative_time(order.inserted_at)}
        </time>
      </:col>
      <:col :let={order} label={gettext("Products")} class="w-full" card_label={false}>
        <ul class="space-y-2">
          <li :for={item <- order.items} class="flex items-center gap-3">
            <img
              src={item.product.photo}
              alt=""
              class="size-10 shrink-0 rounded-md bg-gray-100 object-cover"
              loading="lazy"
            />
            <.link
              :if={!item.product.deleted_at}
              navigate={~p"/products/#{item.product}"}
              class="min-w-0 flex-1 truncate text-left font-medium text-gray-900 hover:text-red-700 hover:underline"
            >
              {item.product.title}
            </.link>
            <span :if={item.product.deleted_at} class="min-w-0 flex-1 truncate text-left">
              {item.product.title}
            </span>
            <span class="text-gray-500 tabular-nums whitespace-nowrap">× {item.quantity}</span>
          </li>
          <li :if={order.items == []} class="text-gray-500">
            {gettext("The products of this order were deleted.")}
          </li>
        </ul>
      </:col>
      <:col :let={order} label={gettext("Units")} class="text-right tabular-nums">
        {order.items |> Enum.map(& &1.quantity) |> Enum.sum()}
      </:col>
      <:col :let={order} label={gettext("Status")} class="whitespace-nowrap">
        <.badge class={status_class(order.status)}>{status_text(order.status)}</.badge>
        <time
          :if={order.closed_at}
          class="mt-1 block text-xs text-gray-500"
          datetime={DateTime.to_iso8601(order.closed_at)}
          title={format_date(order.closed_at)}
        >
          {relative_time(order.closed_at)}
        </time>
      </:col>
      <:action :let={order}>
        <div :if={order.status == "ordered"} class="flex justify-end gap-2">
          <.form for={%{}} action={~p"/purchase_orders/#{order}/receive"} method="post">
            <.button
              type="submit"
              size="sm"
              icon="hero-check"
              aria-label={gettext("Book the delivery of order #%{id}", id: order.id)}
            >
              {gettext("Delivered")}
            </.button>
          </.form>
          <.form for={%{}} action={~p"/purchase_orders/#{order}/cancel"} method="post">
            <.button
              type="submit"
              size="sm"
              variant="secondary"
              aria-label={gettext("Cancel order #%{id}", id: order.id)}
            >
              {gettext("Cancel")}
            </.button>
          </.form>
        </div>
      </:action>
    </.table>

    <.pagination
      page={@result.page}
      total_pages={@result.total_pages}
      total_entries={@result.total_entries}
      per_page={@per_page}
      path={fn page -> ~p"/purchase_orders?#{[page: page]}" end}
    />

    <.empty_state
      :if={@result.entries == []}
      icon="hero-truck"
      title={gettext("No purchase orders yet")}
    >
      {gettext("Order new stock and it shows up here until it is delivered.")}
    </.empty_state>
    """
  end

  defp status_text("ordered"), do: gettext("On the way")
  defp status_text("received"), do: gettext("Delivered")
  defp status_text("cancelled"), do: gettext("Cancelled")

  defp status_class("ordered"), do: "bg-amber-50 text-amber-800 ring-amber-600/20"
  defp status_class("received"), do: "bg-emerald-50 text-emerald-800 ring-emerald-600/20"
  defp status_class("cancelled"), do: "bg-gray-100 text-gray-700 ring-gray-200"
end
