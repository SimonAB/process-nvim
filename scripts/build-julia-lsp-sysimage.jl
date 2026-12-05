# Build a local LanguageServer sysimage without adding dependencies to its environment.
# Usage: julia --startup-file=no scripts/build-julia-lsp-sysimage.jl OUTPUT [PROJECT [TRACE]]

using Pkg, SHA

length(ARGS) in (1, 2, 3) || error("Expected OUTPUT, optional PROJECT and TRACE")
output = abspath(ARGS[1])
project = length(ARGS) >= 2 ? abspath(ARGS[2]) :
    joinpath(first(DEPOT_PATH), "environments", "nvim-lspconfig")
trace_files = length(ARGS) == 3 ? [abspath(ARGS[3])] : String[]
all(isfile, trace_files) || error("Precompile trace file does not exist")
manifest = joinpath(project, "Manifest.toml")
isfile(manifest) || error("LanguageServer environment has no Manifest.toml: $project")
manifest_hash = bytes2hex(sha256(read(manifest)))
shim = joinpath(@__DIR__, "julia-lsp-responsive.jl")
shim_hash = bytes2hex(sha256(read(shim)))
mkpath(dirname(output))

# PackageCompiler belongs to a disposable builder, not the language-server project.
mktempdir() do builder
    Pkg.activate(builder)
    Pkg.add("PackageCompiler")
    @eval using PackageCompiler
    temporary_image = output * ".building"
    try
        Base.invokelatest(PackageCompiler.create_sysimage, [:LanguageServer];
            project=project, sysimage_path=temporary_image,
            precompile_statements_file=trace_files, script=shim)
        manifest_hash == bytes2hex(sha256(read(manifest))) ||
            error("LanguageServer environment changed during the build; please rebuild")
        shim_hash == bytes2hex(sha256(read(shim))) ||
            error("Responsiveness shim changed during the build; please rebuild")
        mv(temporary_image, output; force=true)
        write(output * ".meta", string(VERSION, '\n', manifest_hash, '\n', shim_hash, '\n'))
    finally
        isfile(temporary_image) && rm(temporary_image)
    end
end
println("Built $output for Julia $VERSION")
