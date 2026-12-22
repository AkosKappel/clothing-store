defmodule ClothingStoreWeb.ActivityComponents do
  @moduledoc "The activity feed: one line per event, with an icon and a relative time."
  use ClothingStoreWeb, :html

  import ClothingStoreWeb.Helpers

  alias ClothingStore.ActivityFeed.Event

  @doc "A list of feed events, newest first, rendered from a stream."
  attr :id, :string, required: true
  attr :events, :any, required: true, doc: "a stream of `ActivityFeed.Event`s"
  attr :class, :any, default: nil

  def activity_list(assigns) do
    ~H"""
    <ol id={@id} phx-update="stream" class={["divide-y divide-gray-100", @class]}>
      <li :for={{dom_id, event} <- @events} id={dom_id} class="flex items-start gap-3 py-3">
        <span class={["mt-0.5 rounded-full p-1.5", icon_class(event.kind)]}>
          <.icon name={kind_icon(event.kind)} class="block size-4" />
        </span>
        <p class="min-w-0 flex-1 text-sm text-gray-800">
          <.event_text event={event} />
        </p>
        <time
          datetime={DateTime.to_iso8601(event.inserted_at)}
          title={format_date(event.inserted_at)}
          class="text-xs whitespace-nowrap text-gray-500"
        >
          {relative_time(event.inserted_at)}
        </time>
      </li>
    </ol>
    """
  end

  attr :event, Event, required: true

  defp event_text(%{event: %{kind: "sale"}} = assigns) do
    ~H"""
    {gettext("Sale: %{items}",
      items:
        Enum.map_join(@event.data["items"], ", ", fn [title, quantity] ->
          "#{quantity} × #{title}"
        end)
    )} · <span class="font-medium">{format_price(Decimal.new(@event.data["total"]))}</span>
    """
  end

  defp event_text(%{event: %{kind: "delivery"}} = assigns) do
    ~H"""
    <.link navigate={~p"/purchase_orders"} class="font-medium hover:text-red-700 hover:underline">
      {gettext("Order #%{id}", id: @event.data["order_id"])}
    </.link>
    {gettext("was delivered:")} {ngettext("1 unit", "%{count} units", @event.data["units"])}, {ngettext(
      "1 product",
      "%{count} products",
      @event.data["products"]
    )}
    """
  end

  defp event_text(%{event: %{kind: "created"}} = assigns) do
    ~H"""
    {gettext("New product:")} <.product_link event={@event} />
    """
  end

  defp event_text(%{event: %{kind: "restored"}} = assigns) do
    ~H"""
    <.product_link event={@event} /> {gettext("was restored after a delete")}
    """
  end

  defp event_text(%{event: %{kind: "deleted"}} = assigns) do
    ~H"""
    <span class="font-medium">{@event.product_title}</span> {gettext("was deleted")}
    """
  end

  defp event_text(assigns) do
    ~H"""
    <.product_link event={@event} />{if @event.kind == "restocked",
      do: " " <> gettext("restocked"),
      else: ""}: {@event.data
    |> Map.get("changes", %{})
    |> Enum.map_join(" · ", &change_text/1)}
    """
  end

  attr :event, Event, required: true

  defp product_link(%{event: %{product_id: nil}} = assigns),
    do: ~H"""
    <span class="font-medium">{@event.product_title}</span>
    """

  defp product_link(assigns) do
    ~H"""
    <.link
      navigate={~p"/products/#{@event.product_id}"}
      class="font-medium hover:text-red-700 hover:underline"
    >
      {@event.product_title}
    </.link>
    """
  end

  @doc "One change as text: `stock 5 → 3`, `price 79,90 € → 69,90 €`, `description edited`."
  def change_text({field, _values}) when field in ["description", "photo"],
    do: gettext("%{field} changed", field: field_label(field))

  def change_text({"discount_percent", [old, new]}),
    do: gettext("discount %{old} → %{new}", old: percent_text(old), new: percent_text(new))

  def change_text({"discount_" <> _dates, _values}), do: gettext("discount dates changed")

  def change_text({"price", [old, new]}),
    do:
      gettext("price %{old} → %{new}",
        old: format_price(Decimal.new(to_string(old))),
        new: format_price(Decimal.new(to_string(new)))
      )

  def change_text({"tags", [old, new]}),
    do:
      gettext("tags %{old} → %{new}",
        old: Enum.join(old, ", ") |> blank_dash(),
        new: Enum.join(new, ", ") |> blank_dash()
      )

  def change_text({field, [old, new]}),
    do: gettext("%{field} %{old} → %{new}", field: field_label(field), old: old, new: new)

  defp field_label("title"), do: gettext("title")
  defp field_label("category"), do: gettext("category")
  defp field_label("stock"), do: gettext("stock")
  defp field_label("price"), do: gettext("price")
  defp field_label("description"), do: gettext("description")
  defp field_label("photo"), do: gettext("photo")
  defp field_label("tags"), do: gettext("tags")
  defp field_label(field), do: field

  defp percent_text(nil), do: gettext("none")
  defp percent_text(percent), do: "#{percent} %"

  defp blank_dash(""), do: "–"
  defp blank_dash(text), do: text

  defp kind_icon("created"), do: "hero-plus-mini"
  defp kind_icon("deleted"), do: "hero-trash-mini"
  defp kind_icon("restored"), do: "hero-arrow-uturn-left-mini"
  defp kind_icon("restocked"), do: "hero-arrow-up-tray-mini"
  defp kind_icon("delivery"), do: "hero-truck-mini"
  defp kind_icon("sale"), do: "hero-shopping-bag-mini"
  defp kind_icon(_updated), do: "hero-pencil-mini"

  defp icon_class("sale"), do: "bg-emerald-50 text-emerald-700"
  defp icon_class("deleted"), do: "bg-rose-50 text-rose-700"
  defp icon_class("created"), do: "bg-sky-50 text-sky-700"
  defp icon_class(_other), do: "bg-gray-100 text-gray-600"
end
