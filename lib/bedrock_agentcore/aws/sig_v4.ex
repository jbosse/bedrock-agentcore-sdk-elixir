defmodule BedrockAgentcore.Aws.SigV4 do
  @moduledoc false

  alias BedrockAgentcore.Aws.Credentials

  @algorithm "AWS4-HMAC-SHA256"

  @spec sign_headers(
          atom() | String.t(),
          String.t(),
          map() | keyword(),
          iodata() | nil,
          keyword()
        ) ::
          {:ok, map()} | {:error, :missing_credentials}
  def sign_headers(method, url, headers \\ %{}, body \\ "", opts \\ []) do
    service = Keyword.get(opts, :service, "bedrock-agentcore")
    datetime = Keyword.get(opts, :datetime, DateTime.utc_now())

    with {:ok, creds} <- Credentials.resolve(opts),
         {:ok, uri} <- parse_uri(url) do
      amz_date = format_amz_date(datetime)
      date_stamp = format_date(datetime)
      payload_hash = body |> normalize_body() |> sha256_hex()

      canonical_headers_map =
        headers
        |> normalize_headers()
        |> Map.put_new("host", build_host(uri))
        |> Map.put("x-amz-date", amz_date)
        |> maybe_put_session_token(creds)

      {canonical_headers, signed_headers} = canonical_headers(canonical_headers_map)

      canonical_request =
        [
          method |> normalize_method(),
          canonical_uri(uri.path),
          canonical_query(uri.query),
          canonical_headers,
          signed_headers,
          payload_hash
        ]
        |> Enum.join("\n")

      credential_scope = credential_scope(date_stamp, creds.region, service)

      string_to_sign =
        [
          @algorithm,
          amz_date,
          credential_scope,
          sha256_hex(canonical_request)
        ]
        |> Enum.join("\n")

      signature =
        signing_key(date_stamp, creds.region, service, creds.secret_access_key)
        |> hmac_hex(string_to_sign)

      authorization =
        "#{@algorithm} Credential=#{creds.access_key_id}/#{credential_scope}, SignedHeaders=#{signed_headers}, Signature=#{signature}"

      {:ok, Map.put(canonical_headers_map, "authorization", authorization)}
    end
  end

  @spec presign_url(atom() | String.t(), String.t(), map() | keyword(), keyword()) ::
          {:ok, String.t()} | {:error, :missing_credentials}
  def presign_url(method, url, headers \\ %{}, opts \\ []) do
    service = Keyword.get(opts, :service, "bedrock-agentcore")
    datetime = Keyword.get(opts, :datetime, DateTime.utc_now())
    expires = Keyword.get(opts, :expires, 300)

    with {:ok, creds} <- Credentials.resolve(opts),
         {:ok, uri} <- parse_uri(url) do
      amz_date = format_amz_date(datetime)
      date_stamp = format_date(datetime)
      credential_scope = credential_scope(date_stamp, creds.region, service)

      base_headers =
        headers
        |> normalize_headers()
        |> Map.put_new("host", build_host(uri))

      {_canonical_headers, signed_headers} = canonical_headers(base_headers)

      query_pairs =
        parse_query(uri.query) ++
          [
            {"X-Amz-Algorithm", @algorithm},
            {"X-Amz-Credential", "#{creds.access_key_id}/#{credential_scope}"},
            {"X-Amz-Date", amz_date},
            {"X-Amz-Expires", to_string(expires)},
            {"X-Amz-SignedHeaders", signed_headers}
          ]

      query_pairs =
        if creds.session_token do
          query_pairs ++ [{"X-Amz-Security-Token", creds.session_token}]
        else
          query_pairs
        end

      canonical_query_string = canonical_query_from_pairs(query_pairs)
      {canonical_headers_value, signed_headers_value} = canonical_headers(base_headers)

      canonical_request =
        [
          method |> normalize_method(),
          canonical_uri(uri.path),
          canonical_query_string,
          canonical_headers_value,
          signed_headers_value,
          sha256_hex("")
        ]
        |> Enum.join("\n")

      string_to_sign =
        [
          @algorithm,
          amz_date,
          credential_scope,
          sha256_hex(canonical_request)
        ]
        |> Enum.join("\n")

      signature =
        signing_key(date_stamp, creds.region, service, creds.secret_access_key)
        |> hmac_hex(string_to_sign)

      final_query = canonical_query_string <> "&X-Amz-Signature=" <> signature
      {:ok, uri |> Map.put(:query, final_query) |> URI.to_string()}
    end
  end

  defp parse_uri(url) when is_binary(url) do
    uri = URI.parse(url)

    if uri.scheme in ["http", "https", "wss", "ws"] and is_binary(uri.host) do
      {:ok, uri}
    else
      {:error, :invalid_url}
    end
  end

  defp normalize_body(nil), do: ""
  defp normalize_body(body) when is_binary(body), do: body
  defp normalize_body(body) when is_list(body), do: IO.iodata_to_binary(body)

  defp normalize_body(body) when is_map(body) or is_list(body) do
    Jason.encode!(body)
  end

  defp normalize_body(body), do: to_string(body)

  defp normalize_method(method) when is_atom(method),
    do: method |> Atom.to_string() |> String.upcase()

  defp normalize_method(method) when is_binary(method), do: String.upcase(method)

  defp normalize_headers(headers) when is_list(headers),
    do: headers |> Enum.into(%{}) |> normalize_headers()

  defp normalize_headers(headers) when is_map(headers) do
    headers
    |> Enum.reduce(%{}, fn {key, value}, acc ->
      Map.put(acc, key |> to_string() |> String.downcase(), normalize_header_value(value))
    end)
  end

  defp normalize_header_value(value) when is_binary(value),
    do: value |> String.trim() |> String.replace(~r/\s+/, " ")

  defp normalize_header_value(value), do: value |> to_string() |> normalize_header_value()

  defp maybe_put_session_token(headers, %{session_token: nil}), do: headers

  defp maybe_put_session_token(headers, %{session_token: token}),
    do: Map.put(headers, "x-amz-security-token", token)

  defp canonical_headers(headers_map) do
    headers =
      headers_map
      |> Enum.sort_by(fn {k, _v} -> k end)

    canonical_headers_value =
      headers
      |> Enum.map_join("\n", fn {key, value} -> "#{key}:#{value}" end)
      |> Kernel.<>("\n")

    signed_headers =
      headers
      |> Enum.map_join(";", fn {key, _value} -> key end)

    {canonical_headers_value, signed_headers}
  end

  defp canonical_uri(nil), do: "/"
  defp canonical_uri(""), do: "/"

  defp canonical_uri(path) do
    normalized = if String.starts_with?(path, "/"), do: path, else: "/" <> path

    normalized
    |> String.split("/", trim: false)
    |> Enum.map_join("/", &aws_encode/1)
  end

  defp canonical_query(nil), do: ""
  defp canonical_query(""), do: ""

  defp canonical_query(query) do
    query
    |> parse_query()
    |> canonical_query_from_pairs()
  end

  defp parse_query(nil), do: []
  defp parse_query(""), do: []

  defp parse_query(query) do
    URI.query_decoder(query)
    |> Enum.to_list()
  end

  defp canonical_query_from_pairs(pairs) do
    pairs
    |> Enum.map(fn {key, value} -> {aws_encode(to_string(key)), aws_encode(to_string(value))} end)
    |> Enum.sort()
    |> Enum.map_join("&", fn {key, value} -> "#{key}=#{value}" end)
  end

  defp credential_scope(date_stamp, region, service) do
    "#{date_stamp}/#{region}/#{service}/aws4_request"
  end

  defp signing_key(date_stamp, region, service, secret_access_key) do
    k_date = hmac("AWS4" <> secret_access_key, date_stamp)
    k_region = hmac(k_date, region)
    k_service = hmac(k_region, service)
    hmac(k_service, "aws4_request")
  end

  defp hmac(key, data), do: :crypto.mac(:hmac, :sha256, key, data)

  defp hmac_hex(key, data) do
    key
    |> hmac(data)
    |> Base.encode16(case: :lower)
  end

  defp sha256_hex(data) do
    :crypto.hash(:sha256, data)
    |> Base.encode16(case: :lower)
  end

  defp format_amz_date(%DateTime{} = datetime) do
    datetime
    |> DateTime.truncate(:second)
    |> Calendar.strftime("%Y%m%dT%H%M%SZ")
  end

  defp format_date(%DateTime{} = datetime) do
    datetime
    |> DateTime.truncate(:second)
    |> Calendar.strftime("%Y%m%d")
  end

  defp build_host(%URI{host: host, port: nil}), do: host

  defp build_host(%URI{host: host, scheme: scheme, port: port})
       when (scheme == "https" and port == 443) or (scheme == "http" and port == 80) do
    host
  end

  defp build_host(%URI{host: host, port: port}), do: "#{host}:#{port}"

  defp aws_encode(value) do
    value
    |> :unicode.characters_to_binary()
    |> then(fn bin ->
      for <<char <- bin>>, into: "" do
        if unreserved?(char) do
          <<char>>
        else
          "%" <> Base.encode16(<<char>>, case: :upper)
        end
      end
    end)
  end

  defp unreserved?(char) do
    (char >= ?A and char <= ?Z) or
      (char >= ?a and char <= ?z) or
      (char >= ?0 and char <= ?9) or
      char in [?-, ?_, ?., ?~]
  end
end
