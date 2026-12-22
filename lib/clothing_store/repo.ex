defmodule ClothingStore.Repo do
  use Ecto.Repo,
    otp_app: :clothing_store,
    adapter: Ecto.Adapters.Postgres

  import Ecto.Query, only: [exclude: 2, limit: 2, offset: 2]

  @doc """
  One page of an ordered `query`, with the counts a pager needs. The page is clamped
  to the existing pages.
  """
  def paginate(query, page, per_page) do
    total_entries = query |> exclude(:order_by) |> exclude(:preload) |> aggregate(:count)
    total_pages = max(ceil(total_entries / per_page), 1)
    page = page |> max(1) |> min(total_pages)
    entries = query |> limit(^per_page) |> offset(^((page - 1) * per_page)) |> all()

    %{entries: entries, page: page, total_pages: total_pages, total_entries: total_entries}
  end
end
