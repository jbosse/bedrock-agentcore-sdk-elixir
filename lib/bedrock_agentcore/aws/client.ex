defmodule BedrockAgentcore.Aws.Client do
  @moduledoc false

  alias BedrockAgentcore.Aws.Operations
  alias BedrockAgentcore.Aws.SigV4
  alias BedrockAgentcore.Endpoints
  alias BedrockAgentcore.UserAgent

  @type error_reason ::
          {:unknown_operation, atom()}
          | {:missing_path_param, String.t()}
          | {:http_error, non_neg_integer(), map() | String.t()}
          | {:transport_error, term()}
          | {:signing_error, term()}

  @spec invoke(atom(), map() | keyword(), keyword()) :: {:ok, map()} | {:error, error_reason()}
  def invoke(operation, params \\ %{}, opts \\ []) do
    case Operations.fetch(operation) do
      {:ok, metadata} -> request(metadata, params, opts)
      :error -> {:error, {:unknown_operation, operation}}
    end
  end

  @spec invoke!(atom(), map() | keyword(), keyword()) :: map()
  def invoke!(operation, params \\ %{}, opts \\ []) do
    case invoke(operation, params, opts) do
      {:ok, body} -> body
      {:error, reason} -> raise "BedrockAgentcore AWS call failed: #{inspect(reason)}"
    end
  end

  defp request(%{service: service, method: method, path: path_template}, params, opts) do
    params = normalize_params(params)
    path_keys = path_placeholders(path_template)

    with {:ok, path} <- interpolate_path(path_template, path_keys, params) do
      remaining_params = Map.drop(params, path_keys)
      endpoint = endpoint_for(service, opts)
      {query_params, body_map} = split_query_and_body(method, remaining_params)
      url = build_url(endpoint, path, query_params)
      body = encode_body(body_map)

      headers =
        %{
          "accept" => "application/json",
          "user-agent" => UserAgent.build(Keyword.get(opts, :integration_source))
        }
        |> maybe_put_content_type(body)

      signing_opts =
        opts
        |> Keyword.put_new(:region, Endpoints.resolve_region(Keyword.get(opts, :region)))
        |> Keyword.put(:service, service_name(service))

      case SigV4.sign_headers(method, url, headers, body, signing_opts) do
        {:ok, signed_headers} ->
          do_request(method, url, signed_headers, body, opts)

        {:error, reason} ->
          {:error, {:signing_error, reason}}
      end
    end
  end

  defp do_request(method, url, headers, body, opts) do
    request_options = [
      method: method,
      url: url,
      headers: Map.to_list(headers),
      body: body,
      receive_timeout: Keyword.get(opts, :receive_timeout, 30_000),
      retry: false
    ]

    case Req.request(request_options) do
      {:ok, %Req.Response{status: status, body: response_body}}
      when status >= 200 and status < 300 ->
        {:ok, decode_response_body(response_body)}

      {:ok, %Req.Response{status: status, body: response_body}} ->
        {:error, {:http_error, status, decode_response_body(response_body)}}

      {:error, error} ->
        {:error, {:transport_error, error}}
    end
  end

  defp split_query_and_body(method, params) when method in [:get, :delete],
    do: {drop_nil_values(params), %{}}

  defp split_query_and_body(_method, params), do: {%{}, drop_nil_values(params)}

  defp maybe_put_content_type(headers, ""), do: headers

  defp maybe_put_content_type(headers, _body),
    do: Map.put(headers, "content-type", "application/json")

  defp build_url(endpoint, path, query_params) do
    query =
      query_params
      |> Enum.sort_by(fn {key, _value} -> key end)
      |> Enum.map_join("&", fn {key, value} ->
        "#{URI.encode_www_form(to_string(key))}=#{URI.encode_www_form(to_string(value))}"
      end)

    if query == "" do
      endpoint <> path
    else
      endpoint <> path <> "?" <> query
    end
  end

  defp encode_body(map) when map == %{}, do: ""
  defp encode_body(map), do: Jason.encode!(map)

  defp decode_response_body(body) when is_map(body), do: body
  defp decode_response_body(body) when body in [nil, ""], do: %{}

  defp decode_response_body(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, decoded} -> decoded
      {:error, _reason} -> %{"raw" => body}
    end
  end

  defp decode_response_body(body), do: %{"raw" => inspect(body)}

  defp endpoint_for(:data_plane, opts),
    do: Endpoints.data_plane_endpoint(Keyword.get(opts, :region))

  defp endpoint_for(:control_plane, opts),
    do: Endpoints.control_plane_endpoint(Keyword.get(opts, :region))

  defp service_name(:data_plane), do: "bedrock-agentcore"
  defp service_name(:control_plane), do: "bedrock-agentcore-control"

  defp path_placeholders(template) do
    Regex.scan(~r/{([^}]+)}/, template, capture: :all_but_first)
    |> List.flatten()
  end

  defp interpolate_path(template, keys, params) do
    Enum.reduce_while(keys, {:ok, template}, fn key, {:ok, acc_path} ->
      case Map.fetch(params, key) do
        {:ok, value} ->
          encoded_value = encode_path_segment(value)
          {:cont, {:ok, String.replace(acc_path, "{" <> key <> "}", encoded_value)}}

        :error ->
          {:halt, {:error, {:missing_path_param, key}}}
      end
    end)
  end

  defp encode_path_segment(value) do
    value
    |> to_string()
    |> URI.encode(&URI.char_unreserved?/1)
  end

  defp normalize_params(params) when is_list(params) do
    params
    |> Enum.into(%{})
    |> normalize_params()
  end

  defp normalize_params(params) when is_map(params) do
    Enum.reduce(params, %{}, fn {key, value}, acc ->
      normalized_key = normalize_key(key)
      Map.put(acc, normalized_key, normalize_value(value))
    end)
  end

  defp normalize_value(value) when is_map(value), do: normalize_params(value)

  defp normalize_value(value) when is_list(value) do
    Enum.map(value, fn
      item when is_map(item) -> normalize_params(item)
      item -> item
    end)
  end

  defp normalize_value(value), do: value

  defp normalize_key(key) when is_binary(key), do: key

  defp normalize_key(key) when is_atom(key) do
    key
    |> Atom.to_string()
    |> Macro.camelize()
    |> decapitalize()
  end

  defp decapitalize(<<head, tail::binary>>) when head >= ?A and head <= ?Z do
    <<head + 32, tail::binary>>
  end

  defp decapitalize(value), do: value

  defp drop_nil_values(map) do
    map
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)
    |> Map.new()
  end
end
