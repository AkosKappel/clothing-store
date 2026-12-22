defmodule ClothingStoreWeb.ProductImportLiveTest do
  use ClothingStoreWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import ClothingStore.ProductsFixtures

  alias ClothingStore.Products
  alias ClothingStoreWeb.CSV

  setup :register_and_log_in_user

  defp import_csv(conn, csv) do
    path = Path.join(System.tmp_dir!(), "import-#{System.unique_integer([:positive])}.csv")
    File.write!(path, csv)
    on_exit(fn -> File.rm(path) end)
    post(conn, ~p"/products/import", file: %Plug.Upload{path: path, filename: "products.csv"})
  end

  test "CSV.decode/1 reads what CSV.encode/1 writes" do
    rows = [
      ["id", "title"],
      ["1", "a,b"],
      ["2", ~s(say "hi")],
      ["3", "line\nbreak"],
      ["4", "Žltý"]
    ]

    assert CSV.decode(CSV.encode(rows)) == {:ok, rows}
    assert CSV.decode(<<0xEF, 0xBB, 0xBF>> <> "a,b\n\nc,\n") == {:ok, [["a", "b"], ["c", ""]]}
    assert CSV.decode(~s("open)) == :error
  end

  test "an export can be edited and imported back", %{conn: conn} do
    product = product_fixture(title: "Linen shirt", stock: 3)

    csv =
      CSV.encode([
        ~w(id title category tags price stock),
        [product.id, "Linen shirt", "Shirts", "summer, linen", "39.90", 12],
        [nil, "=Wool coat", "Coats", "", "199", 4]
      ])

    conn = import_csv(conn, csv)
    assert redirected_to(conn) == ~p"/products"
    assert Phoenix.Flash.get(conn.assigns.flash, :info) == "Imported: 1 added, 1 updated."
    assert %{stock: 12, tags: ["summer", "linen"]} = Products.get_product!(product.id)

    assert [%{title: "=Wool coat", photo: "/images/logo.svg"}] =
             Products.list_products(%{"q" => "Wool"})
  end

  test "two rows for the same product both apply, in order" do
    product = product_fixture(title: "Linen shirt")

    rows = [
      %{"id" => to_string(product.id), "stock" => "5"},
      %{"id" => to_string(product.id), "title" => "Wool shirt"}
    ]

    assert Products.Import.import_products(rows) == {:ok, %{created: 0, updated: 2}}
    assert %{stock: 5, title: "Wool shirt"} = Products.get_product!(product.id)
  end

  test "a new stock for a product with sizes is refused, not ignored" do
    product = product_fixture(variants: [%{size: "S", stock: 2}, %{size: "M", stock: 3}])
    row = %{"id" => to_string(product.id), "title" => "Linen shirt"}

    assert {:error, [{2, "stock is the total" <> _}]} =
             Products.Import.import_products([Map.put(row, "stock", "9")])

    # an unchanged or empty stock is fine
    for stock <- ["5", ""] do
      assert {:ok, %{updated: 1}} =
               Products.Import.import_products([Map.put(row, "stock", stock)])
    end
  end

  test "one invalid row imports nothing and names the line", %{conn: conn} do
    csv = "title,category,price,stock\nGood,Shirts,10,1\nBad,Shirts,-5,1\n"

    html = conn |> import_csv(csv) |> html_response(200)
    assert html =~ "Line 3: price must be greater than or equal to 0"
    assert Products.list_products(%{"q" => "Good"}) == []
  end

  test "a row the database refuses undoes the rows before it" do
    product = product_fixture(title: "Linen shirt", stock: 3)
    versions = length(Products.History.list_versions(product.id))
    Phoenix.PubSub.subscribe(ClothingStore.PubSub, "products")

    rows = [
      %{"id" => to_string(product.id), "stock" => "9"},
      %{"title" => "Good", "category" => "Shirts", "price" => "10", "stock" => "1"},
      # valid for the changeset, but Postgres stores no NUL bytes
      %{"title" => "Bad\0", "category" => "Shirts", "price" => "10", "stock" => "1"}
    ]

    assert_raise Postgrex.Error, fn -> Products.Import.import_products(rows) end

    assert Products.get_product!(product.id).stock == 3
    assert length(Products.History.list_versions(product.id)) == versions
    assert Products.list_products(%{"q" => "Good"}) == []
    refute_received {_event, _product}
  end

  test "files that can't be used are refused", %{conn: conn} do
    for {csv, message} <- [
          {"foo,bar\n1,2\n", "The first line must name the columns"},
          {~s("broken), "a readable CSV file"},
          {"title\nBad\0\n", "a readable CSV file"},
          {"title\n" <> String.duplicate("x", 100_000), "larger than 100 KB"}
        ],
        do: assert(conn |> import_csv(csv) |> html_response(200) =~ message)

    html = conn |> post(~p"/products/import", %{}) |> html_response(200)
    assert html =~ "Choose a CSV file first"
  end

  test "the page posts the file", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/products/import")

    assert has_element?(
             lv,
             ~s(#import-form[action="/products/import"][enctype="multipart/form-data"] input[type=file][name=file])
           )
  end

  test "open pages hear about an import once and show it", %{conn: conn} do
    product = product_fixture(title: "Linen shirt")

    pages =
      for path <- [
            ~p"/",
            ~p"/products",
            ~p"/products/#{product}",
            ~p"/shop",
            ~p"/shop/#{product}"
          ] do
        {:ok, lv, _html} = live(conn, path)
        lv
      end

    {:ok, form, _html} = live(conn, ~p"/products/#{product}/edit")
    others = for path <- [~p"/statistics", ~p"/transactions"], do: live(conn, path)
    Phoenix.PubSub.subscribe(ClothingStore.PubSub, "products")

    {:ok, _} =
      Products.Import.import_products([
        %{"id" => to_string(product.id), "title" => "Wool shirt"},
        %{"id" => to_string(product.id), "title" => "Silk shirt"},
        %{"title" => "Canvas tote", "category" => "Bags", "price" => "10", "stock" => "1"}
      ])

    id = product.id
    assert_receive {:products_saved, [%{id: ^id}, %{id: ^id}, _new]}
    refute_received {_event, %{id: ^id}}
    for lv <- pages, do: assert(render(lv) =~ "Silk shirt")
    assert hd(pages) |> render() =~ "Canvas tote"
    assert has_element?(form, "#newer-version", "Title")
    for {:ok, lv, _html} <- others, do: assert(render(lv))
  end
end
