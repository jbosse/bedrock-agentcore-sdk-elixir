defmodule BedrockAgentcore.Aws.Operations do
  @moduledoc false

  @typedoc "Operation metadata used by BedrockAgentcore.Aws.Client"
  @type operation :: %{
          service: :data_plane | :control_plane,
          method: :get | :post | :delete | :put | :patch,
          path: String.t()
        }

  @operations %{
    complete_resource_token_auth: %{
      service: :data_plane,
      method: :post,
      path: "/identities/GetResourceTokenOauth2TokenFromSessionUri"
    },
    create_event: %{service: :data_plane, method: :post, path: "/memories/{memoryId}/events"},
    delete_actor: %{
      service: :data_plane,
      method: :delete,
      path: "/memories/{memoryId}/actors/{actorId}"
    },
    delete_browser_session: %{
      service: :data_plane,
      method: :delete,
      path: "/browsers/{browserIdentifier}/sessions/{sessionId}"
    },
    delete_code_interpreter_session: %{
      service: :data_plane,
      method: :delete,
      path: "/code-interpreters/{codeInterpreterIdentifier}/sessions/{sessionId}"
    },
    delete_event: %{
      service: :data_plane,
      method: :delete,
      path: "/memories/{memoryId}/events/{eventId}"
    },
    delete_memory_record: %{
      service: :data_plane,
      method: :delete,
      path: "/memories/{memoryId}/memories/{memoryRecordId}"
    },
    get_browser_session: %{
      service: :data_plane,
      method: :get,
      path: "/browsers/{browserIdentifier}/sessions/{sessionId}"
    },
    get_code_interpreter_session: %{
      service: :data_plane,
      method: :get,
      path: "/code-interpreters/{codeInterpreterIdentifier}/sessions/{sessionId}"
    },
    get_event: %{
      service: :data_plane,
      method: :get,
      path: "/memories/{memoryId}/events/{eventId}"
    },
    get_memory_record: %{
      service: :data_plane,
      method: :get,
      path: "/memories/{memoryId}/memories/{memoryRecordId}"
    },
    get_resource_api_key: %{
      service: :data_plane,
      method: :post,
      path: "/identities/GetResourceApiKey"
    },
    get_resource_oauth2_token: %{
      service: :data_plane,
      method: :post,
      path: "/identities/GetResourceOauth2Token"
    },
    get_workload_access_token: %{
      service: :data_plane,
      method: :post,
      path: "/identities/GetWorkloadAccessToken"
    },
    get_workload_access_token_for_jwt: %{
      service: :data_plane,
      method: :post,
      path: "/identities/GetWorkloadAccessTokenForJWT"
    },
    get_workload_access_token_for_user_id: %{
      service: :data_plane,
      method: :post,
      path: "/identities/GetWorkloadAccessTokenForUserId"
    },
    invoke_code_interpreter: %{
      service: :data_plane,
      method: :post,
      path: "/code-interpreters/{codeInterpreterIdentifier}/sessions/{sessionId}/invoke"
    },
    list_actors: %{service: :data_plane, method: :get, path: "/memories/{memoryId}/actors"},
    list_browser_sessions: %{
      service: :data_plane,
      method: :get,
      path: "/browsers/{browserIdentifier}/sessions"
    },
    list_code_interpreter_sessions: %{
      service: :data_plane,
      method: :get,
      path: "/code-interpreters/{codeInterpreterIdentifier}/sessions"
    },
    list_events: %{service: :data_plane, method: :get, path: "/memories/{memoryId}/events"},
    list_memory_records: %{
      service: :data_plane,
      method: :get,
      path: "/memories/{memoryId}/memories"
    },
    list_sessions: %{service: :data_plane, method: :get, path: "/memories/{memoryId}/sessions"},
    retrieve_memory_records: %{
      service: :data_plane,
      method: :post,
      path: "/memories/{memoryId}/retrieve"
    },
    start_browser_session: %{service: :data_plane, method: :post, path: "/browsers/start-session"},
    start_code_interpreter_session: %{
      service: :data_plane,
      method: :post,
      path: "/code-interpreters/start-session"
    },
    stop_browser_session: %{
      service: :data_plane,
      method: :post,
      path: "/browsers/{browserIdentifier}/sessions/{sessionId}/stop"
    },
    stop_code_interpreter_session: %{
      service: :data_plane,
      method: :post,
      path: "/code-interpreters/{codeInterpreterIdentifier}/sessions/{sessionId}/stop"
    },
    update_browser_stream: %{
      service: :data_plane,
      method: :post,
      path: "/browsers/{browserIdentifier}/sessions/{sessionId}/streams/update"
    },
    create_api_key_credential_provider: %{
      service: :control_plane,
      method: :post,
      path: "/identities/credentials-provider/api-key"
    },
    create_browser: %{service: :control_plane, method: :post, path: "/browsers"},
    create_code_interpreter: %{service: :control_plane, method: :post, path: "/code-interpreters"},
    create_gateway: %{service: :control_plane, method: :post, path: "/gateways"},
    create_gateway_target: %{service: :control_plane, method: :post, path: "/targets"},
    create_memory: %{service: :control_plane, method: :post, path: "/memories"},
    create_oauth2_credential_provider: %{
      service: :control_plane,
      method: :post,
      path: "/identities/credentials-provider/oauth2"
    },
    create_workload_identity: %{
      service: :control_plane,
      method: :post,
      path: "/identities/workload"
    },
    delete_browser: %{service: :control_plane, method: :delete, path: "/browsers/{browserId}"},
    delete_code_interpreter: %{
      service: :control_plane,
      method: :delete,
      path: "/code-interpreters/{codeInterpreterId}"
    },
    delete_gateway: %{service: :control_plane, method: :delete, path: "/gateways/{gatewayId}"},
    delete_gateway_target: %{
      service: :control_plane,
      method: :delete,
      path: "/targets/{targetId}"
    },
    delete_memory: %{service: :control_plane, method: :delete, path: "/memories/{memoryId}"},
    delete_oauth2_credential_provider: %{
      service: :control_plane,
      method: :delete,
      path: "/identities/credentials-provider/oauth2/{name}"
    },
    delete_workload_identity: %{
      service: :control_plane,
      method: :delete,
      path: "/identities/workload/{name}"
    },
    get_browser: %{service: :control_plane, method: :get, path: "/browsers/{browserId}"},
    get_code_interpreter: %{
      service: :control_plane,
      method: :get,
      path: "/code-interpreters/{codeInterpreterId}"
    },
    get_gateway: %{service: :control_plane, method: :get, path: "/gateways/{gatewayId}"},
    get_gateway_target: %{service: :control_plane, method: :get, path: "/targets/{targetId}"},
    get_memory: %{service: :control_plane, method: :get, path: "/memories/{memoryId}"},
    get_oauth2_credential_provider: %{
      service: :control_plane,
      method: :get,
      path: "/identities/credentials-provider/oauth2/{name}"
    },
    get_workload_identity: %{
      service: :control_plane,
      method: :get,
      path: "/identities/workload/{name}"
    },
    list_browsers: %{service: :control_plane, method: :get, path: "/browsers"},
    list_code_interpreters: %{service: :control_plane, method: :get, path: "/code-interpreters"},
    list_gateways: %{service: :control_plane, method: :get, path: "/gateways"},
    list_gateway_targets: %{service: :control_plane, method: :get, path: "/targets"},
    list_memories: %{service: :control_plane, method: :get, path: "/memories"},
    list_oauth2_credential_providers: %{
      service: :control_plane,
      method: :get,
      path: "/identities/credentials-provider/oauth2"
    },
    list_workload_identities: %{
      service: :control_plane,
      method: :get,
      path: "/identities/workload"
    },
    update_gateway_target: %{
      service: :control_plane,
      method: :post,
      path: "/targets/{targetId}/update"
    },
    update_memory: %{service: :control_plane, method: :post, path: "/memories/{memoryId}/update"},
    update_oauth2_credential_provider: %{
      service: :control_plane,
      method: :post,
      path: "/identities/credentials-provider/oauth2/{name}/update"
    },
    update_workload_identity: %{
      service: :control_plane,
      method: :post,
      path: "/identities/workload/{name}/update"
    }
  }

  @spec all() :: map()
  def all, do: @operations

  @spec fetch(atom()) :: {:ok, operation()} | :error
  def fetch(operation), do: Map.fetch(@operations, operation)

  @spec fetch!(atom()) :: operation()
  def fetch!(operation), do: Map.fetch!(@operations, operation)
end
