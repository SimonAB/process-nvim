# Local compatibility shim for LanguageServer 6.0.1 / JuliaWorkspaces 13.5.0.
# Keep semantic queries serial, but return to the dispatch queue between files.
# Remove this shim when moving to JETLS; do not apply it to untested server versions.
using LanguageServer

# A trained sysimage may already contain these methods. Replacing them would
# invalidate the request code that the image was built to preserve.
if !isdefined(LanguageServer, :LOCAL_DIAGNOSTIC_SWEEPS)

if pkgversion(LanguageServer) == v"6.0.1" &&
        pkgversion(LanguageServer.JuliaWorkspaces) == v"13.5.0"
    @eval LanguageServer begin
        const LOCAL_DIAGNOSTIC_SWEEPS = WeakKeyDict{Any,Any}()

        function run_diagnostic_publish_sweep(server)
            server.workspace === nothing && return
            schedule_publish_sweep!(server)
        end

        function publish_file_diagnostics_testitems(server, uris::Vector{URI})
            # didOpen/didChange must not start a full semantic query ahead of hover.
            # The queued pass publishes the same diagnostics after the short debounce.
            server.workspace === nothing && return
            schedule_publish_sweep!(server)
        end

        function handle_publish_sweep_msg!(server, generation)
            server._sweep_pending || return
            generation == server._sweep_generation || return
            if isready(server.combined_msg_queue) &&
                    time() - server._sweep_first_dirty_time < SWEEP_MAX_LATENCY_SECONDS[]
                put!(server.combined_msg_queue, (type=:publish_sweep, generation=generation))
                return
            end
            state = get(LOCAL_DIAGNOSTIC_SWEEPS, server, nothing)
            if state === nothing || state.generation != generation
                run_testitem_publish_sweep(server)
                files = collect(JuliaWorkspaces.get_text_files(server.workspace))
                # Give edited files priority without changing the workspace's analysis scope.
                sort!(files; by=uri -> !haskey(server._open_file_versions, uri))
                state = (generation=generation, files=files, next=Ref(1), hashes=Dict{URI,UInt}())
                LOCAL_DIAGNOSTIC_SWEEPS[server] = state
            end
            if state.next[] <= length(state.files)
                uri = state.files[state.next[]]
                state.next[] += 1
                if JuliaWorkspaces.has_file(server.workspace, uri)
                    value = hash(JuliaWorkspaces.get_diagnostic(server.workspace, uri))
                    state.hashes[uri] = value
                    old = server._published_hashes.diagnostics
                    if get(old, uri, nothing) != value
                        if !server.clientcapability_workspace_diagnostic_refreshsupport
                            publish_diagnostics(server, [uri], URI[], URI[])
                        end
                        old[uri] = value
                    end
                end
            end
            if state.next[] > length(state.files)
                old = server._published_hashes.diagnostics
                deleted = setdiff(Set(keys(old)), keys(state.hashes))
                if !server.clientcapability_workspace_diagnostic_refreshsupport
                    for uri in deleted
                        JSONRPC.send(server.jr_endpoint,
                            textDocument_publishDiagnostics_notification_type,
                            PublishDiagnosticsParams(uri, missing, Diagnostic[]))
                    end
                end
                empty!(old)
                merge!(old, state.hashes)
                reconcile_indirect_file_watchers(server)
                delete!(LOCAL_DIAGNOSTIC_SWEEPS, server)
                server._sweep_pending = false
                server._sweep_timer = nothing
            else
                # Only the dispatch loop evaluates queries; the timer queues a continuation.
                server._sweep_timer = Timer(0.01) do _
                    try
                        put!(server.combined_msg_queue, (type=:publish_sweep, generation=generation))
                    catch
                        # Shutdown closes the queue before outstanding timers finish.
                    end
                end
            end
            return
        end
    end
end

if pkgversion(LanguageServer) == v"6.0.1" &&
        pkgversion(LanguageServer.JuliaWorkspaces) == v"13.5.0"
    @eval LanguageServer.JuliaWorkspaces begin
        function _get_hover_text(rt, uri, index)
            cst = derived_julia_legacy_syntax_tree(rt, uri)
            cst === nothing && return nothing

            # Keyword documentation is independent of the project's semantic environment.
            keyword_expr = get_expr1(cst, index - 1)
            if keyword_expr isa CSTParser.EXPR && _keyword_doc_key(keyword_expr) in (:using, :import)
                documentation = _get_keyword_hover(keyword_expr, "")
                isempty(documentation) || return _sanitize_docstring(documentation)
            end

            root = derived_best_root_for_uri(rt, uri)
            if root !== nothing
                # Per-file analysis meta (the inventory architecture's per-file pass),
                # not the whole-closure static-lint meta: a name declared in a SIBLING
                # file is resolved here as a plain-data `TreeRef`, which the hover
                # rendering re-attaches to its inventory item + defining-file docstring
                # at the last mile. Same env selection as `derived_file_analysis`.
                project_uri = derived_project_uri_for_root(rt, root)
                meta_dict = derived_file_analysis(rt, root, uri).meta
                env = project_uri !== nothing ? derived_environment(rt, project_uri) : derived_stdlib_only_env(rt)
                path = derived_file_module_path(rt, root, uri)
            else
                meta_dict = _empty_hover_meta_dict
                env = _empty_hover_env
                path = nothing
            end

            offset = index - 1  # Convert 1-based string index to 0-based CSTParser offset
            x = get_expr1(cst, offset)

            x isa CSTParser.EXPR && CSTParser.isoperator(x) && _resolve_op_ref(x, env, meta_dict, rt, root, path)
            documentation = _get_hover(x, "", x, env, meta_dict, rt, root)
            documentation = _get_closer_hover(x, documentation)
            documentation = _get_keyword_hover(x, documentation)
            documentation = _get_fcall_position(x, documentation, env, meta_dict, rt, root)
            documentation = _sanitize_docstring(documentation)

            return isempty(documentation) ? nothing : documentation
        end
    end
end
end
