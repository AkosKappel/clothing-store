defmodule ClothingStore.Products.Photos do
  @moduledoc """
  Uploaded product photos. Each upload is decoded and re-encoded to WebP by libvips,
  so what is served is always a fresh image without metadata (no GPS, no hidden payload),
  at most 1600px on its longer side. Files get random names in the uploads
  directory, which the nightly reset empties.

  A process stores them one after another: decoding takes a few hundred MB for some
  images, so a few at once would use up the container's memory.
  """
  use GenServer

  alias Vix.Vips.{Image, Operation}

  @max_side 1600
  # both bound the memory a decode can take: phones take 12 to 24 MP photos with 3 bytes
  # per pixel, while a 16-bit PNG has up to 8
  @max_pixels 25_000_000
  @max_decoded_bytes 100_000_000
  # the uploads only live until the nightly reset; this keeps one day of abuse small
  @max_files 300

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts), do: {:ok, nil}

  # hibernating frees the image, which would otherwise stay in memory until the next upload
  @impl true
  def handle_call({:store, binary}, _from, state),
    do: {:reply, store_now(binary), state, :hibernate}

  @doc "The directory uploaded photos are stored in and served from (`/uploads/...`)."
  def dir, do: Application.fetch_env!(:clothing_store, :uploads_dir)

  @doc "Whether `path` is the public path of a stored upload, as `store/1` returns them."
  def upload_path?(path), do: Regex.match?(~r"\A/uploads/[0-9a-f]{32}\.webp\z", path)

  @doc """
  Re-encodes a JPEG, PNG or WebP image and stores it. Returns `{:ok, public_path}` or
  `{:error, reason}`, where reason is `:not_an_image`, `:full`, `:too_large` or `:unreadable`.
  """
  def store(binary) when is_binary(binary),
    do: GenServer.call(__MODULE__, {:store, binary}, :infinity)

  # the directory is configuration and the name random hex: nothing comes from the visitor
  # sobelow_skip ["Traversal.FileModule"]
  defp store_now(binary) do
    with :ok <- check_type(binary),
         :ok <- check_room(),
         {:ok, webp} <- reencode(binary) do
      name = Base.encode16(:crypto.strong_rand_bytes(16), case: :lower) <> ".webp"
      File.mkdir_p!(dir())
      File.write!(Path.join(dir(), name), webp)
      {:ok, "/uploads/" <> name}
    end
  end

  @doc "Deletes every stored upload."
  # only the names listed in the configured directory
  # sobelow_skip ["Traversal.FileModule"]
  def clear do
    # the directory stays: in production it is a mount point, which can't be removed
    case File.ls(dir()) do
      {:ok, files} -> Enum.each(files, &File.rm!(Path.join(dir(), &1)))
      {:error, :enoent} -> :ok
    end
  end

  # by content, not by the name or type the browser claims
  defp check_type(<<0xFF, 0xD8, 0xFF, _::binary>>), do: :ok
  defp check_type(<<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A, _::binary>>), do: :ok
  defp check_type(<<"RIFF", _size::binary-size(4), "WEBP", _::binary>>), do: :ok
  defp check_type(_binary), do: {:error, :not_an_image}

  defp check_room do
    case File.ls(dir()) do
      {:ok, files} when length(files) >= @max_files ->
        {:error, :full}

      _ ->
        :ok
    end
  end

  defp reencode(binary) do
    # new_from_buffer reads only the header, so the size is checked before decoding
    with {:ok, header} <- Image.new_from_buffer(binary),
         true <- decodable?(header),
         {:ok, image} <-
           Operation.thumbnail_buffer(binary, @max_side, height: @max_side, size: :VIPS_SIZE_DOWN),
         {:ok, webp} <- Image.write_to_buffer(image, ".webp[Q=80,strip]") do
      {:ok, webp}
    else
      false -> {:error, :too_large}
      {:error, _reason} -> {:error, :unreadable}
    end
  end

  defp decodable?(header) do
    pixels = Image.width(header) * Image.height(header)
    bytes_per_sample = if Image.format(header) == :VIPS_FORMAT_USHORT, do: 2, else: 1

    pixels <= @max_pixels and
      pixels * Image.bands(header) * bytes_per_sample <= @max_decoded_bytes
  end
end
