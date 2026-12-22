defmodule ClothingStoreWeb.ProductLive.Import do
  @moduledoc """
  The page for importing products from a CSV file. It posts to
  `ProductImportController`, which renders the same page again when rows need fixing.
  """
  use ClothingStoreWeb, :live_view

  alias ClothingStoreWeb.ProductHTML

  @impl true
  def mount(_params, _session, socket),
    do: {:ok, assign(socket, page_title: gettext("Import products"), errors: [])}

  @impl true
  def render(assigns), do: ProductHTML.import_form(assigns)
end
