defmodule ClothingStoreWeb.PurchaseOrderLive.New do
  @moduledoc """
  The order form: quantities filled in for what sells faster than the stock lasts,
  and the rest of the catalogue below. Posts to `PurchaseOrderController`. It doesn't
  refresh live, so nothing changes under the quantities being typed.
  """
  use ClothingStoreWeb, :live_view

  alias ClothingStore.Purchasing

  @impl true
  def mount(_params, _session, socket) do
    {suggested, others} = Enum.split_with(Purchasing.suggestions(), &(&1.suggested > 0))

    {:ok,
     assign(socket,
       page_title: gettext("Order new stock"),
       suggested: suggested,
       others: others
     )}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.back navigate={~p"/purchase_orders"}>{gettext("Purchase orders")}</.back>
    <.header>
      {gettext("Order new stock")}
      <:subtitle>
        {gettext(
          "The suggestions cover another 30 days of sales like the last ones and top up what is low, less what is on the way."
        )}
      </:subtitle>
    </.header>

    <.form for={%{}} id="order-form" action={~p"/purchase_orders"} method="post">
      <section class="card p-5 sm:p-6" aria-labelledby="suggested-title">
        <h2 id="suggested-title" class="font-semibold text-gray-900">{gettext("Suggested")}</h2>
        <.rows :if={@suggested != []} rows={@suggested} />
        <p :if={@suggested == []} class="mt-2 text-sm text-gray-600">
          {gettext("The stock covers the next 30 days. You can still order anything below.")}
        </p>
      </section>

      <details :if={@others != []} class="card mt-6 p-5 sm:p-6" open={@suggested == []}>
        <summary class="cursor-pointer font-semibold text-gray-900">
          {gettext("Other products")}
          <span class="font-normal text-gray-500">({length(@others)})</span>
        </summary>
        <.rows rows={@others} />
      </details>

      <div class="mt-6 flex justify-end gap-3">
        <.button navigate={~p"/purchase_orders"} variant="secondary">{gettext("Cancel")}</.button>
        <.button type="submit" icon="hero-check">{gettext("Place the order")}</.button>
      </div>
    </.form>
    """
  end

  attr :rows, :list, required: true

  defp rows(assigns) do
    ~H"""
    <ul class="mt-3 divide-y divide-gray-100">
      <li :for={row <- @rows} class="flex items-center gap-4 py-3">
        <img
          src={row.product.photo}
          alt=""
          class="size-12 shrink-0 rounded-md bg-gray-100 object-cover"
          loading="lazy"
        />
        <div class="min-w-0 flex-1">
          <label for={"quantity-#{row.product.id}"} class="block font-medium text-gray-900">
            {row.product.title}
          </label>
          <p class="mt-1 flex flex-wrap items-center gap-x-3 gap-y-1 text-sm text-gray-600">
            <.stock_badge stock={row.product.stock} />
            {gettext("%{count} sold in 30 days", count: row.sold)}
            <span :if={row.incoming > 0}>{gettext("%{count} on the way", count: row.incoming)}</span>
          </p>
        </div>
        <div class="w-24 shrink-0">
          <.input
            id={"quantity-#{row.product.id}"}
            name={"quantities[#{row.product.id}]"}
            type="number"
            value={if row.suggested > 0, do: row.suggested}
            min="0"
            max={Purchasing.max_quantity()}
            step="1"
            placeholder="0"
          />
        </div>
      </li>
    </ul>
    """
  end
end
