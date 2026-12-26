struct ResultSelection: Equatable {
    var index = 0
    var isSettingsButtonSelected = false
    var extensionButton: ExtensionButton?

    func clamped(toResultCount resultCount: Int) -> ResultSelection {
        var selection = self
        selection.index = min(index, max(resultCount - 1, 0))
        return selection
    }

    func moved(by offset: Int, wraps: Bool, resultCount: Int) -> ResultSelection {
        guard resultCount > 0 else {
            return ResultSelection(isSettingsButtonSelected: isSettingsButtonSelected || offset > 0 || wraps)
        }
        let settingsButtonPosition = resultCount
        let currentPosition = isSettingsButtonSelected ? settingsButtonPosition : index
        let goesAround = wraps && currentPosition == 0 && offset < 0
        let nextPosition = goesAround
            ? settingsButtonPosition
            : min(max(currentPosition + offset, 0), settingsButtonPosition)
        return ResultSelection(
            index: min(nextPosition, resultCount - 1),
            isSettingsButtonSelected: nextPosition == settingsButtonPosition
        )
    }
}
