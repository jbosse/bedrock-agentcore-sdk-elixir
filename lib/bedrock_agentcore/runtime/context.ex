defmodule BedrockAgentcore.Runtime.RequestContext do
  @moduledoc false

  defstruct [:session_id, :request_headers, :request]

  @type t :: %__MODULE__{
          session_id: String.t() | nil,
          request_headers: map() | nil,
          request: term()
        }
end

defmodule BedrockAgentcore.Runtime.BedrockAgentCoreContext do
  @moduledoc false

  @workload_access_token_key {:bedrock_agentcore, :workload_access_token}
  @oauth2_callback_url_key {:bedrock_agentcore, :oauth2_callback_url}
  @request_id_key {:bedrock_agentcore, :request_id}
  @session_id_key {:bedrock_agentcore, :session_id}
  @request_headers_key {:bedrock_agentcore, :request_headers}

  def set_workload_access_token(token), do: Process.put(@workload_access_token_key, token)
  def get_workload_access_token, do: Process.get(@workload_access_token_key)

  def set_oauth2_callback_url(url), do: Process.put(@oauth2_callback_url_key, url)
  def get_oauth2_callback_url, do: Process.get(@oauth2_callback_url_key)

  def set_request_context(request_id, session_id \\ nil) do
    Process.put(@request_id_key, request_id)
    Process.put(@session_id_key, session_id)
    :ok
  end

  def get_request_id, do: Process.get(@request_id_key)
  def get_session_id, do: Process.get(@session_id_key)

  def set_request_headers(headers), do: Process.put(@request_headers_key, headers)
  def get_request_headers, do: Process.get(@request_headers_key)
end
