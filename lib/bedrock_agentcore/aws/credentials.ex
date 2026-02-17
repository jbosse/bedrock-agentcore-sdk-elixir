defmodule BedrockAgentcore.Aws.Credentials do
  @moduledoc false

  alias BedrockAgentcore.Endpoints

  @enforce_keys [:access_key_id, :secret_access_key, :region]
  defstruct [:access_key_id, :secret_access_key, :session_token, :region]

  @type t :: %__MODULE__{
          access_key_id: String.t(),
          secret_access_key: String.t(),
          session_token: String.t() | nil,
          region: String.t()
        }

  @type input :: keyword() | map() | t()

  @spec resolve(input()) :: {:ok, t()} | {:error, :missing_credentials}
  def resolve(%__MODULE__{} = creds), do: {:ok, creds}

  def resolve(opts) when is_list(opts) do
    opts
    |> Enum.into(%{})
    |> resolve()
  end

  def resolve(opts) when is_map(opts) do
    region =
      opts[:region] || opts["region"] ||
        Endpoints.resolve_region(nil)

    access_key_id =
      opts[:access_key_id] || opts["access_key_id"] || System.get_env("AWS_ACCESS_KEY_ID")

    secret_access_key =
      opts[:secret_access_key] || opts["secret_access_key"] ||
        System.get_env("AWS_SECRET_ACCESS_KEY")

    session_token =
      opts[:session_token] || opts["session_token"] || System.get_env("AWS_SESSION_TOKEN")

    with true <- is_binary(access_key_id) and access_key_id != "",
         true <- is_binary(secret_access_key) and secret_access_key != "" do
      {:ok,
       %__MODULE__{
         access_key_id: access_key_id,
         secret_access_key: secret_access_key,
         session_token: session_token,
         region: region
       }}
    else
      _ -> {:error, :missing_credentials}
    end
  end
end
