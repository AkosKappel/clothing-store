defmodule ClothingStoreWeb.ShopComponents do
  @moduledoc "Pieces of the public storefront."
  use ClothingStoreWeb, :html

  alias ClothingStore.Products

  @doc "How available a product or size is, in a customer's words."
  attr :stock, :integer, required: true

  def availability(assigns) do
    assigns = assign(assigns, :low_stock, Products.low_stock())

    ~H"""
    <span class={[
      "text-sm font-medium",
      cond do
        @stock == 0 -> "text-gray-500"
        @stock <= @low_stock -> "text-amber-800"
        true -> "text-emerald-800"
      end
    ]}>
      {cond do
        @stock == 0 -> gettext("Sold out")
        @stock <= @low_stock -> gettext("Only %{count} left", count: @stock)
        true -> gettext("In stock")
      end}
    </span>
    """
  end
end
