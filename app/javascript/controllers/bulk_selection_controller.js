import { Controller } from "@hotwired/stimulus"

// Row selection for a bulk action: keeps the "select all" box, the selected
// count and the submit buttons in sync with the row checkboxes.
export default class extends Controller {
  static targets = ["item", "all", "count", "submit"]

  itemTargetConnected() {
    this.update()
  }

  itemTargetDisconnected() {
    this.update()
  }

  toggleRow(event) {
    if (event.target.closest("a, button, input")) return

    const item = this.itemTargets.find((checkbox) => event.currentTarget.contains(checkbox))
    if (!item) return

    item.checked = !item.checked
    this.update()
  }

  toggleAll() {
    this.itemTargets.forEach((item) => { item.checked = this.allTarget.checked })
    this.update()
  }

  update() {
    if (!this.hasSubmitTarget) return

    const total = this.itemTargets.length
    const selected = this.itemTargets.filter((item) => item.checked).length

    this.countTarget.textContent = selected
    this.submitTargets.forEach((button) => { button.disabled = selected === 0 })
    this.allTarget.checked = total > 0 && selected === total
    this.allTarget.indeterminate = selected > 0 && selected < total
  }
}
