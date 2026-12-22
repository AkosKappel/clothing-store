defmodule ClothingStore.Products.Import do
  @moduledoc """
  Creates and updates products from the rows of an import file, all or nothing.
  """

  alias ClothingStore.Products
  alias ClothingStore.Products.Product

  @max_rows 100
  # what a new product gets when the import leaves these columns out
  @defaults %{"description" => "Imported product.", "photo" => "/images/logo.svg"}
  @fields ~w(title category price stock tags description photo)

  @sizes_message "stock is the total of this product's sizes: leave it empty here and change the sizes on the product's form"

  @doc "The most rows one import may have."
  def max_rows, do: @max_rows

  @doc """
  Creates and updates products from imported rows: maps with string keys
  (`"id"`, `"title"`, `"category"`, `"price"`, `"stock"`, `"tags"`, `"description"`,
  `"photo"`). A row whose id matches a product updates the columns it has; any other
  row creates a product. Every row is validated first, and nothing is saved unless all
  of them are valid and the new products fit in the catalogue.

  Returns `{:ok, %{created: n, updated: n}}` or `{:error, [{row_number, message}]}`,
  where row 1 is the header line.
  """
  def import_products(rows) when length(rows) > @max_rows,
    do: {:error, [{1, "An import can have at most #{@max_rows} rows"}]}

  def import_products(rows) do
    plans = rows |> Enum.with_index(2) |> Enum.map(fn {row, line} -> {line, plan(row)} end)
    errors = for {line, {:error, message}} <- plans, do: {line, message}
    creates = Enum.count(plans, &match?({_, {:create, _}}, &1))

    cond do
      errors != [] ->
        {:error, errors}

      Products.count_products() + creates > Products.max_products() ->
        {:error,
         [{1, "The import would go over the demo's limit of #{Products.max_products()} products"}]}

      true ->
        save(plans)
    end
  end

  # the products are read again as they are saved: an earlier row, a sale or a delete
  # may have changed them since the rows were planned
  defp save(plans) do
    case Products.save_all(for {line, {action, attrs}} <- plans, do: {line, action, attrs}) do
      {:ok, counts} -> {:ok, counts}
      {:error, {line, :not_found}} -> {:error, [{line, "This product was just deleted"}]}
      {:error, {line, changeset}} -> {:error, [{line, changeset_message(changeset)}]}
    end
  end

  defp plan(row) do
    attrs =
      row
      |> Map.take(@fields)
      |> Map.reject(fn {_key, value} -> String.trim(value) == "" end)
      |> Map.update("tags", nil, &Products.parse_tags/1)
      |> Map.reject(fn {_key, value} -> is_nil(value) end)

    product = Products.get_product(row["id"])

    {action, changeset} =
      case product do
        nil -> {:create, Product.changeset(%Product{}, Map.merge(@defaults, attrs))}
        product -> {{:update, product.id}, Product.changeset(product, attrs)}
      end

    cond do
      not changeset.valid? -> {:error, changeset_message(changeset)}
      product && sizes_stock_changed?(product, attrs["stock"]) -> {:error, @sizes_message}
      action == :create -> {:create, Map.merge(@defaults, attrs)}
      true -> {action, attrs}
    end
  end

  # the stock of a product with sizes is their total, so another number would be ignored
  defp sizes_stock_changed?(%Product{variants: []}, _stock), do: false
  defp sizes_stock_changed?(_product, nil), do: false
  defp sizes_stock_changed?(product, stock), do: String.trim(stock) != to_string(product.stock)

  defp changeset_message(changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
    |> Enum.map_join("; ", fn {field, messages} -> "#{field} #{Enum.join(messages, ", ")}" end)
  end
end
