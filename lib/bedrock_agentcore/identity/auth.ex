defmodule BedrockAgentcore.Identity.Auth do
  @moduledoc """
  Authentication helpers equivalent to Python decorator utilities.

  These helpers wrap a callback and inject credentials before executing it.
  """

  alias BedrockAgentcore.Endpoints
  alias BedrockAgentcore.Identity.Client
  alias BedrockAgentcore.Runtime.BedrockAgentCoreContext

  @spec with_access_token(keyword(), (String.t() -> term())) :: {:ok, term()} | {:error, term()}
  def with_access_token(opts, fun) when is_function(fun, 1) do
    region = Keyword.get(opts, :region, Endpoints.resolve_region(nil))
    client = Client.new(region, Keyword.get(opts, :aws_opts, []))

    callback_url =
      Keyword.get(opts, :callback_url, BedrockAgentCoreContext.get_oauth2_callback_url())

    with {:ok, agent_identity_token} <- resolve_agent_identity_token(opts),
         {:ok, access_token} <-
           Client.get_token(
             client,
             provider_name: Keyword.fetch!(opts, :provider_name),
             scopes: Keyword.fetch!(opts, :scopes),
             auth_flow: Keyword.fetch!(opts, :auth_flow),
             agent_identity_token: agent_identity_token,
             on_auth_url: Keyword.get(opts, :on_auth_url),
             callback_url: callback_url,
             force_authentication: Keyword.get(opts, :force_authentication, false),
             token_poller: Keyword.get(opts, :token_poller),
             custom_state: Keyword.get(opts, :custom_state),
             custom_parameters: Keyword.get(opts, :custom_parameters)
           ) do
      {:ok, fun.(access_token)}
    end
  rescue
    error in KeyError -> {:error, error}
  end

  @spec with_api_key(keyword(), (String.t() -> term())) :: {:ok, term()} | {:error, term()}
  def with_api_key(opts, fun) when is_function(fun, 1) do
    region = Keyword.get(opts, :region, Endpoints.resolve_region(nil))
    client = Client.new(region, Keyword.get(opts, :aws_opts, []))

    with {:ok, agent_identity_token} <- resolve_agent_identity_token(opts),
         {:ok, api_key} <-
           Client.get_api_key(
             client,
             provider_name: Keyword.fetch!(opts, :provider_name),
             agent_identity_token: agent_identity_token
           ) do
      {:ok, fun.(api_key)}
    end
  rescue
    error in KeyError -> {:error, error}
  end

  @doc """
  Executes `fun` with an IAM JWT access token.

  This helper expects a token fetcher callback because STS federation setup is
  account-specific. Use:

      with_iam_access_token(token_fetcher: fn -> {:ok, token} end, fn token -> ... end)
  """
  @spec with_iam_access_token(keyword(), (String.t() -> term())) ::
          {:ok, term()} | {:error, term()}
  def with_iam_access_token(opts, fun) when is_function(fun, 1) do
    case Keyword.get(opts, :token_fetcher) do
      fetcher when is_function(fetcher, 0) ->
        with {:ok, token} <- fetcher.() do
          {:ok, fun.(token)}
        end

      _ ->
        {:error, :token_fetcher_required}
    end
  end

  defp resolve_agent_identity_token(opts) do
    token =
      Keyword.get(
        opts,
        :agent_identity_token,
        BedrockAgentCoreContext.get_workload_access_token()
      )

    if is_binary(token) and token != "" do
      {:ok, token}
    else
      {:error, :missing_agent_identity_token}
    end
  end
end
