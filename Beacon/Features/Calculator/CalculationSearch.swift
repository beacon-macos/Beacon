import Foundation

/// Answers arithmetic and currency conversions typed into the launcher.
@MainActor
final class CalculationSearch {
    /// Called when an answer may have changed because currency names or exchange rates finished loading.
    var onChange: (() -> Void)?

    private let exchangeRates: ExchangeRates
    private let locale: Locale
    private var currencyNames: CurrencyNames?
    private var isLoadingCurrencyNames = false

    init(exchangeRates: ExchangeRates, locale: Locale = .autoupdatingCurrent) {
        self.exchangeRates = exchangeRates
        self.locale = locale
        exchangeRates.onChange = { [weak self] in
            self?.onChange?()
        }
    }

    func result(for query: String) -> LauncherResult? {
        let expression = query.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "=")))
        return arithmeticResult(for: expression) ?? conversionResult(for: expression)
    }

    func reloadExchangeRates() {
        exchangeRates.refresh()
        onChange?()
    }

    // MARK: - Arithmetic

    private func arithmeticResult(for expression: String) -> LauncherResult? {
        guard let value = Calculator.evaluate(expression, locale: locale) else { return nil }
        return LauncherResult(
            id: LauncherResultID.calculation,
            title: "\(expression) = \(Calculator.format(value, locale: locale))",
            subtitle: "Calculator",
            symbolName: "plus.forwardslash.minus",
            tint: .sand,
            target: .copy(Calculator.format(value, locale: locale, usesGrouping: false))
        )
    }

    // MARK: - Currency conversion

    private func conversionResult(for expression: String) -> LauncherResult? {
        guard let conversion = conversion(in: expression) else { return nil }
        exchangeRates.refreshIfNeeded()

        guard let snapshot = exchangeRates.snapshot else { return missingRatesResult(for: conversion) }
        guard let rate = exchangeRates.rate(from: conversion.source, to: conversion.target) else { return nil }

        let convertedAmount = conversion.amount * rate
        let currencies = "\(currencyName(conversion.source)) → \(currencyName(conversion.target))"
        return conversionResult(
            title: "\(sourceAmount(of: conversion)) = "
                + "\(CurrencyConversion.format(convertedAmount, locale: locale)) \(conversion.target)",
            subtitle: "\(currencies) · Rates from \(formattedDate(of: snapshot))",
            target: .copy(CurrencyConversion.format(convertedAmount, locale: locale, usesGrouping: false))
        )
    }

    private func missingRatesResult(for conversion: CurrencyConversion) -> LauncherResult {
        conversionResult(
            title: "\(sourceAmount(of: conversion)) → \(conversion.target)",
            subtitle: exchangeRates.isLoading
                ? "Loading exchange rates…"
                : "Couldn’t load exchange rates. Press Return to try again.",
            target: .reloadExchangeRates
        )
    }

    private func conversionResult(title: String, subtitle: String, target: LauncherTarget) -> LauncherResult {
        LauncherResult(
            id: LauncherResultID.calculation,
            title: title,
            subtitle: subtitle,
            symbolName: "dollarsign.arrow.circlepath",
            tint: .green,
            target: target
        )
    }

    private func conversion(in expression: String) -> CurrencyConversion? {
        guard CurrencyNames.mightContainConversion(expression) else { return nil }
        guard let currencyNames else {
            loadCurrencyNames()
            return nil
        }
        return CurrencyConversion.parse(
            expression,
            names: currencyNames,
            localCurrency: locale.currency?.identifier,
            locale: locale
        )
    }

    /// Building the names of every currency in every language is slow, so it waits for the first conversion.
    private func loadCurrencyNames() {
        guard !isLoadingCurrencyNames else { return }
        isLoadingCurrencyNames = true
        Task {
            currencyNames = await Task.detached(priority: .userInitiated) { CurrencyNames.shared }.value
            onChange?()
        }
    }

    private func sourceAmount(of conversion: CurrencyConversion) -> String {
        "\(Calculator.format(conversion.amount, locale: locale)) \(conversion.source)"
    }

    private func currencyName(_ code: String) -> String {
        locale.localizedString(forCurrencyCode: code) ?? code
    }

    private func formattedDate(of snapshot: ExchangeRates.Snapshot) -> String {
        guard let date = try? Date(snapshot.date, strategy: .iso8601.year().month().day()) else { return snapshot.date }
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, timeZone: .gmt))
    }
}
