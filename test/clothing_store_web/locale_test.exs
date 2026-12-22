defmodule ClothingStoreWeb.LocaleTest do
  use ClothingStoreWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "?locale= sets the cookie and redirects back without the parameter", %{conn: conn} do
    conn = get(conn, "/about?locale=de&x=1")

    assert redirected_to(conn) == "/about?x=1"
    assert conn.resp_cookies["locale"].value == "de"
  end

  test "list parameters and a doubled leading slash survive the redirect", %{conn: conn} do
    assert conn |> get("/shop?locale=de&tags[]=x") |> redirected_to() == "/shop?tags[]=x"

    # set by hand: the test client reads "//shop" as a host
    conn = %{build_conn(:get, "/shop?locale=de") | request_path: "//shop"}
    assert conn |> ClothingStoreWeb.Endpoint.call([]) |> redirected_to() == "/shop"
  end

  test "the language links keep the page's query", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/shop?q=shirt")
    assert has_element?(lv, ~s(#language a[href="?locale=de&q=shirt"]))

    lv |> form("#shop-filter", %{q: "coat"}) |> render_change()
    assert has_element?(lv, ~s(#language a[href="?locale=de&q=coat"]))

    assert conn |> get("/about?x=1&locale=fr") |> html_response(200) =~ "?locale=sk&amp;x=1"
  end

  test "an unknown locale is ignored", %{conn: conn} do
    conn = conn |> put_req_cookie("locale", "xx") |> get(~p"/users/log_in?locale=fr")

    assert html_response(conn, 200) =~ ~s(<html lang="en")
  end

  test "the cookie picks the language of pages and LiveViews", %{conn: conn} do
    conn = put_req_cookie(conn, "locale", "de")

    assert conn |> get(~p"/users/log_in") |> html_response(200) =~ ~s(<html lang="de")

    {:ok, _lv, html} = live(conn, ~p"/users/log_in")
    assert html =~ "Demo ausprobieren"

    {:ok, _lv, html} = conn |> put_req_cookie("locale", "sk") |> live(~p"/users/log_in")
    assert html =~ "Vyskúšať demo"
  end
end
