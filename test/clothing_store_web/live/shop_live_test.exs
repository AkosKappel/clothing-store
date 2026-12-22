defmodule ClothingStoreWeb.ShopLiveTest do
  # not async: the pages listen on the shared "products" topic
  use ClothingStoreWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import ClothingStore.ProductsFixtures

  alias ClothingStore.{Products, Transactions}

  test "visitors see the catalogue without logging in or managing it", %{conn: conn} do
    product_fixture(title: "Linen shirt", stock: 3, price: "54.90")
    product_fixture(title: "Wool scarf", stock: 0)

    html = conn |> get(~p"/shop") |> html_response(200)
    assert html =~ "Linen shirt"
    assert html =~ "54,90 €"
    assert html =~ "Only 3 left"
    assert html =~ "Sold out"
    refute html =~ "/edit"
    refute html =~ ~s(action="/products)
    refute html =~ "data-open-on-load"
  end

  test "edits, sales, new and deleted products show up live", %{conn: conn} do
    shirt = product_fixture(title: "Linen shirt", stock: 6, price: "54.90")
    {:ok, shop, _html} = live(conn, ~p"/shop")

    {:ok, shirt} = Products.update_product(shirt, %{price: "44.90"})
    assert render(shop) =~ "44,90 €"
    assert has_element?(shop, "#shop-product-#{shirt.id} .live-highlight")
    send(shop.pid, {:unhighlight, shirt.id})
    refute has_element?(shop, ".live-highlight")

    {:ok, _} = Transactions.record_sale([{shirt, 2}])
    assert render(shop) =~ "Only 4 left"

    product_fixture(title: "New hat")
    assert render(shop) =~ "New hat"

    {:ok, _} = Products.delete_product(Products.get_product!(shirt.id))
    refute render(shop) =~ "Linen shirt"
  end

  test "search, category and sort live in the URL", %{conn: conn} do
    product_fixture(title: "Linen shirt", category: "Shirts")
    product_fixture(title: "Black boots", category: "Shoes")
    {:ok, shop, _html} = live(conn, ~p"/shop")

    shop |> form("#shop-filter", category: "Shoes", sort: "price_asc") |> render_change()
    assert_patch(shop, ~p"/shop?#{[category: "Shoes", sort: "price_asc"]}")
    assert render(shop) =~ "Black boots"
    refute render(shop) =~ "Linen shirt"

    shop |> form("#shop-filter", q: "nothing like it") |> render_change()
    assert render(shop) =~ "Nothing matches your search"
  end

  test "malformed filters are ignored", %{conn: conn} do
    product_fixture(title: "Linen shirt")

    for query <- ["q[]=x", "category[a]=x", "sort=nonsense"],
        do: assert(conn |> get("/shop?" <> query) |> html_response(200) =~ "Linen shirt")
  end

  describe "a product page" do
    test "shows its sizes and follows changes", %{conn: conn} do
      product =
        product_fixture(
          title: "Jeans",
          variants: [%{size: "S", stock: 0}, %{size: "M", stock: 9}]
        )

      {:ok, page, html} = live(conn, ~p"/shop/#{product}")
      assert html =~ "Sold out"
      assert html =~ "In stock"

      {:ok, _} = Products.update_product(product, %{title: "Slim jeans"})
      assert page |> element("h1") |> render() =~ "Slim jeans"
    end

    test "goes back to the shop when the product is deleted", %{conn: conn} do
      product = product_fixture(title: "Jeans")
      {:ok, page, _html} = live(conn, ~p"/shop/#{product}")

      {:ok, _} = Products.delete_product(product)
      flash = assert_redirect(page, ~p"/shop")
      assert flash["info"] =~ "no longer available"

      assert_error_sent 404, fn -> get(conn, ~p"/shop/#{product}") end
    end
  end
end
