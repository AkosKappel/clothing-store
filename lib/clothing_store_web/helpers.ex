defmodule ClothingStoreWeb.Helpers do
  @moduledoc "Formatting helpers shared by templates: prices, dates and password rules."

  use Gettext, backend: ClothingStoreWeb.Gettext

  alias ClothingStore.Users.User

  def format_price(price) when is_nil(price), do: "0,00 €"

  def format_price(price) do
    price
    |> Decimal.round(2)
    |> Decimal.to_string()
    |> String.replace(".", ",")
    |> Kernel.<>(" €")
  end

  @doc "Categories for a select, with \"All\" in the current language."
  def category_options(categories),
    do:
      for(
        category <- categories,
        do: {if(category == "All", do: gettext("All"), else: category), category}
      )

  @doc "`Calendar.strftime/3` with the month names in the current language."
  def strftime(date, format) do
    Calendar.strftime(date, format,
      month_names: &month_name/1,
      abbreviated_month_names: &abbreviated_month_name/1
    )
  end

  defp month_name(month) do
    Enum.at(
      [
        gettext("January"),
        gettext("February"),
        gettext("March"),
        gettext("April"),
        gettext("May"),
        gettext("June"),
        gettext("July"),
        gettext("August"),
        gettext("September"),
        gettext("October"),
        gettext("November"),
        gettext("December")
      ],
      month - 1
    )
  end

  defp abbreviated_month_name(month) do
    Enum.at(
      [
        pgettext("month", "Jan"),
        pgettext("month", "Feb"),
        pgettext("month", "Mar"),
        pgettext("month", "Apr"),
        pgettext("month", "May"),
        pgettext("month", "Jun"),
        pgettext("month", "Jul"),
        pgettext("month", "Aug"),
        pgettext("month", "Sep"),
        pgettext("month", "Oct"),
        pgettext("month", "Nov"),
        pgettext("month", "Dec")
      ],
      month - 1
    )
  end

  def format_date(nil), do: "-"

  def format_date(%DateTime{} = datetime) do
    datetime
    |> DateTime.to_naive()
    |> NaiveDateTime.to_string()
    |> String.replace("T", " ")
    |> String.slice(0..18)
  end

  @doc """
  How long ago `datetime` was, for recent dates ("just now", "5 min ago",
  "3 hours ago", "yesterday", "4 days ago"); the date itself after a week.
  """
  def relative_time(%DateTime{} = datetime, now \\ DateTime.utc_now()) do
    seconds = DateTime.diff(now, datetime)

    cond do
      seconds < 60 -> gettext("just now")
      seconds < 3600 -> gettext("%{count} min ago", count: div(seconds, 60))
      seconds < 86_400 -> ngettext("1 hour ago", "%{count} hours ago", div(seconds, 3600))
      seconds < 2 * 86_400 -> gettext("yesterday")
      seconds < 7 * 86_400 -> ngettext("1 day ago", "%{count} days ago", div(seconds, 86_400))
      true -> datetime |> DateTime.to_date() |> Date.to_iso8601()
    end
  end

  @doc "The password rules as `{label, met?}` pairs, for `CoreComponents.requirements/1`."
  def password_requirements(password, confirmation) do
    password = password || ""
    min_length = User.password_min_length()

    [
      {gettext("At least %{count} characters", count: min_length),
       String.length(password) >= min_length},
      {gettext("Both passwords match"), password != "" and password == confirmation}
    ]
  end

  @doc """
  A rough strength score for a new password, 0 (empty) to 4: length counts most,
  then the mix of lower case, upper case, digits and symbols.
  """
  def password_score(password) when password in [nil, ""], do: 0

  def password_score(password) do
    length = String.length(password)

    classes =
      Enum.count([~r/\p{Ll}/u, ~r/\p{Lu}/u, ~r/\d/, ~r/[^\p{L}\d]/u], &Regex.match?(&1, password))

    score =
      Enum.count(
        [length >= User.password_min_length(), length >= 16, classes >= 2, classes >= 3],
        & &1
      )

    max(score, 1)
  end

  @doc """
  A `"YYYY-MM"` query param as `{param, first_day_of_month}`; anything else is
  `{nil, nil}`, meaning every month.
  """
  def parse_month(month) when is_binary(month) do
    with true <- Regex.match?(~r/^\d{4}-\d{2}$/, month),
         {:ok, date} <- Date.from_iso8601(month <> "-01") do
      {month, date}
    else
      _ -> {nil, nil}
    end
  end

  def parse_month(_month), do: {nil, nil}

  @doc "The `page` query param as a positive number; anything else is the first page."
  def parse_page(page) when is_binary(page) do
    case Integer.parse(page) do
      {page, ""} when page >= 1 -> page
      _ -> 1
    end
  end

  def parse_page(_page), do: 1

  @doc "The query string of the current page, or nil."
  def current_query(assigns) do
    # LiveViews, see ClothingStoreWeb.CurrentPath
    if assigns[:current_path],
      do: assigns[:current_query],
      else: assigns[:conn] && assigns.conn.query_string
  end

  def current_path(assigns) do
    cond do
      # LiveViews, see ClothingStoreWeb.CurrentPath
      assigns[:current_path] -> assigns.current_path
      assigns[:conn] -> assigns.conn.request_path
      true -> "/"
    end
  end
end
