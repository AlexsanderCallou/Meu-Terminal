@{
    # Lint do script-windows.ps1. Regras que não fazem sentido para um script
    # de setup interativo ficam de fora.
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        'PSAvoidUsingWriteHost',               # log colorido é proposital
        'PSAvoidUsingInvokeExpression',         # oh-my-posh/zoxide/scoop usam iex
        'PSUseShouldProcessForStateChangingFunctions'
    )
}
