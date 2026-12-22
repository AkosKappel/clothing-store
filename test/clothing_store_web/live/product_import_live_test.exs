defmodule ClothingStoreWeb.ProductImportLiveTest do
  use ClothingStoreWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import ClothingStore.ProductsFixtures

  alias ClothingStore.Products
  alias ClothingStoreWeb.CSV
  alias ClothingStoreWeb.ProductLive.Import

  setup :register_and_log_in_user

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

  test "an export can be edited and imported back" do
    product = product_fixture(title: "Linen shirt", stock: 3)

    csv =
      CSV.encode([
        ~w(id title category tags price stock),
        [product.id, "Linen shirt", "Shirts", "summer, linen", "39.90", 12],
        [nil, "=Wool coat", "Coats", "", "199", 4]
      ])

    assert Import.import_csv(csv) == {:ok, %{created: 1, updated: 1}}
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

  test "one invalid row imports nothing and names the line" do
    csv = "title,category,price,stock\nGood,Shirts,10,1\nBad,Shirts,-5,1\n"

    assert {:error, [{3, message}]} = Import.import_csv(csv)
    assert message =~ "price must be greater than or equal to 0"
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

  test "files without usable columns are refused" do
    assert {:error, [{1, _}]} = Import.import_csv("foo,bar\n1,2\n")
    assert {:error, [{1, _}]} = Import.import_csv(~s("broken))
  end

  test "the page imports an uploaded file", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/products/import")

    file =
      file_input(lv, "#import-form", :csv, [
        %{name: "products.csv", content: "title,category,price,stock\nCanvas tote,Bags,24.90,5\n"}
      ])

    render_upload(file, "products.csv")
    html = lv |> form("#import-form") |> render_submit()

    assert html =~ "1 added, 0 updated"
    assert [_] = Products.list_products(%{"q" => "Canvas tote"})
  end
end
