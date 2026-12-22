defmodule ClothingStoreWeb.ProductImportController do
  @moduledoc """
  Inventory import from a CSV file in the export's format, posted here so nginx
  rate-limits it. Small files only (`ProductHTML.import_max_bytes/0`,
  `Products.Import.max_rows/0` rows); every row is checked before anything is saved.
  """
  use ClothingStoreWeb, :controller

  alias ClothingStore.Products
  alias ClothingStoreWeb.{CSV, ProductHTML}

  def create(conn, params) do
    with {:ok, csv} <- read_upload(params["file"]),
         {:ok, rows} <- parse(csv),
         {:ok, counts} <- Products.Import.import_products(rows) do
      conn
      |> put_flash(
        :info,
        gettext("Imported: %{created} added, %{updated} updated.",
          created: counts.created,
          updated: counts.updated
        )
      )
      |> redirect(to: ~p"/products")
    else
      {:error, errors} ->
        conn
        |> put_view(html: ProductHTML)
        |> render(:import_form, page_title: gettext("Import products"), errors: errors)
    end
  end

  # the upload's temporary file, written by Plug itself
  # sobelow_skip ["Traversal.FileModule"]
  defp read_upload(%Plug.Upload{path: path}) do
    if File.stat!(path).size <= ProductHTML.import_max_bytes(),
      do: {:ok, File.read!(path)},
      else:
        {:error,
         [
           {1,
            gettext("The file is larger than %{kb} KB",
              kb: div(ProductHTML.import_max_bytes(), 1000)
            )}
         ]}
  end

  defp read_upload(_missing), do: {:error, [{1, gettext("Choose a CSV file first")}]}

  # the rows as maps by column name
  defp parse(csv) do
    # Postgres stores no NUL bytes; they also give away a UTF-16 file
    with false <- String.contains?(csv, <<0>>),
         {:ok, [header | rows]} <- CSV.decode(csv),
         header = Enum.map(header, &(&1 |> String.trim() |> String.downcase())),
         true <- Enum.any?(header, &(&1 in ["id", "title"])) || :no_columns do
      {:ok,
       Enum.map(rows, fn row ->
         header |> Enum.zip(Enum.map(row, &CSV.unguard/1)) |> Map.new()
       end)}
    else
      :no_columns ->
        {:error, [{1, gettext("The first line must name the columns, including id or title")}]}

      _ ->
        {:error, [{1, gettext("This isn't a readable CSV file")}]}
    end
  end
end
