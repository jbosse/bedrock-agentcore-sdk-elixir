defmodule BedrockAgentcore.Identity.Client do
  @moduledoc "High-level client for Bedrock AgentCore Identity APIs."

  alias BedrockAgentcore.Aws.Client, as: AwsClient
  alias BedrockAgentcore.Services.Identity.DefaultTokenPoller

  @type t :: %__MODULE__{region: String.t(), aws_opts: keyword()}
  defstruct [:region, aws_opts: []]

  @spec new(String.t(), keyword()) :: t()
  def new(region, opts \\ []), do: %__MODULE__{region: region, aws_opts: opts}

  @spec create_oauth2_credential_provider(t(), map()) :: {:ok, map()} | {:error, term()}
  def create_oauth2_credential_provider(%__MODULE__{} = client, req) do
    AwsClient.invoke(:create_oauth2_credential_provider, req, request_opts(client))
  end

  @spec create_api_key_credential_provider(t(), map()) :: {:ok, map()} | {:error, term()}
  def create_api_key_credential_provider(%__MODULE__{} = client, req) do
    AwsClient.invoke(:create_api_key_credential_provider, req, request_opts(client))
  end

  @spec get_workload_access_token(t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def get_workload_access_token(%__MODULE__{} = client, workload_name, opts \\ []) do
    params = %{"workloadName" => workload_name}

    cond do
      user_token = Keyword.get(opts, :user_token) ->
        AwsClient.invoke(
          :get_workload_access_token_for_jwt,
          Map.put(params, "userToken", user_token),
          request_opts(client)
        )

      user_id = Keyword.get(opts, :user_id) ->
        AwsClient.invoke(
          :get_workload_access_token_for_user_id,
          Map.put(params, "userId", user_id),
          request_opts(client)
        )

      true ->
        AwsClient.invoke(:get_workload_access_token, params, request_opts(client))
    end
  end

  @spec create_workload_identity(t(), keyword()) :: {:ok, map()} | {:error, term()}
  def create_workload_identity(%__MODULE__{} = client, opts \\ []) do
    params = %{
      "name" => Keyword.get(opts, :name, "workload-#{short_id()}"),
      "allowedResourceOauth2ReturnUrls" =>
        Keyword.get(opts, :allowed_resource_oauth2_return_urls, [])
    }

    AwsClient.invoke(:create_workload_identity, params, request_opts(client))
  end

  @spec update_workload_identity(t(), String.t(), [String.t()]) :: {:ok, map()} | {:error, term()}
  def update_workload_identity(%__MODULE__{} = client, name, allowed_return_urls) do
    params = %{"name" => name, "allowedResourceOauth2ReturnUrls" => allowed_return_urls}
    AwsClient.invoke(:update_workload_identity, params, request_opts(client))
  end

  @spec get_workload_identity(t(), String.t()) :: {:ok, map()} | {:error, term()}
  def get_workload_identity(%__MODULE__{} = client, name) do
    AwsClient.invoke(:get_workload_identity, %{"name" => name}, request_opts(client))
  end

  @spec complete_resource_token_auth(
          t(),
          String.t(),
          {:user_token, String.t()} | {:user_id, String.t()} | map()
        ) ::
          {:ok, map()} | {:error, term()}
  def complete_resource_token_auth(%__MODULE__{} = client, session_uri, user_identifier) do
    user_identifier_value =
      case user_identifier do
        {:user_token, token} ->
          %{"userToken" => token}

        {:user_id, user_id} ->
          %{"userId" => user_id}

        %{"userToken" => _} = identifier ->
          identifier

        %{"userId" => _} = identifier ->
          identifier

        _ ->
          raise ArgumentError,
                "user_identifier must be {:user_token, token}, {:user_id, id}, or map"
      end

    AwsClient.invoke(
      :complete_resource_token_auth,
      %{"sessionUri" => session_uri, "userIdentifier" => user_identifier_value},
      request_opts(client)
    )
  rescue
    error in ArgumentError -> {:error, error}
  end

  @spec get_token(t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def get_token(%__MODULE__{} = client, opts) do
    provider_name = Keyword.fetch!(opts, :provider_name)
    agent_identity_token = Keyword.fetch!(opts, :agent_identity_token)

    request =
      %{
        "resourceCredentialProviderName" => provider_name,
        "scopes" => Keyword.get(opts, :scopes),
        "oauth2Flow" => Keyword.fetch!(opts, :auth_flow),
        "workloadIdentityToken" => agent_identity_token
      }
      |> maybe_put("resourceOauth2ReturnUrl", Keyword.get(opts, :callback_url))
      |> maybe_put("forceAuthentication", Keyword.get(opts, :force_authentication))
      |> maybe_put("customState", Keyword.get(opts, :custom_state))
      |> maybe_put("customParameters", Keyword.get(opts, :custom_parameters))

    with {:ok, response} <-
           AwsClient.invoke(:get_resource_oauth2_token, request, request_opts(client)) do
      cond do
        is_binary(response["accessToken"]) ->
          {:ok, response["accessToken"]}

        is_binary(response["authorizationUrl"]) ->
          auth_url = response["authorizationUrl"]
          maybe_notify_auth_url(Keyword.get(opts, :on_auth_url), auth_url)

          poll_request =
            request
            |> maybe_put("forceAuthentication", false)
            |> maybe_put("sessionUri", response["sessionUri"])

          poll_for_token(client, auth_url, poll_request, opts)

        true ->
          {:error, :identity_service_returned_no_token}
      end
    end
  rescue
    error in KeyError -> {:error, error}
  end

  @spec get_api_key(t(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def get_api_key(%__MODULE__{} = client, opts) do
    req = %{
      "resourceCredentialProviderName" => Keyword.fetch!(opts, :provider_name),
      "workloadIdentityToken" => Keyword.fetch!(opts, :agent_identity_token)
    }

    with {:ok, response} <- AwsClient.invoke(:get_resource_api_key, req, request_opts(client)),
         key when is_binary(key) <- response["apiKey"] do
      {:ok, key}
    else
      {:ok, _response} -> {:error, :missing_api_key}
      error -> error
    end
  rescue
    error in KeyError -> {:error, error}
  end

  defp poll_for_token(client, auth_url, request, opts) do
    poller = Keyword.get(opts, :token_poller, DefaultTokenPoller)

    poll_fun = fn ->
      case AwsClient.invoke(:get_resource_oauth2_token, request, request_opts(client)) do
        {:ok, response} -> response["accessToken"]
        {:error, _reason} -> nil
      end
    end

    case poller.poll_for_token(auth_url, poll_fun, opts) do
      {:ok, token} -> {:ok, token}
      {:error, _} = error -> error
    end
  end

  defp maybe_notify_auth_url(nil, _auth_url), do: :ok

  defp maybe_notify_auth_url(callback, auth_url) when is_function(callback, 1),
    do: callback.(auth_url)

  defp maybe_notify_auth_url(_callback, _auth_url), do: :ok

  defp request_opts(%__MODULE__{} = client) do
    client.aws_opts
    |> Keyword.put_new(:region, client.region)
  end

  defp short_id do
    :crypto.strong_rand_bytes(4)
    |> Base.encode16(case: :lower)
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, false), do: Map.put(map, key, false)
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end
