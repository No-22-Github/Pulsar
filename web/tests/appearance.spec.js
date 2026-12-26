import { test, expect } from '@playwright/test'
import { declarations, setDeclaration } from '../src/appearance.mjs'
import { network } from '../src/adaptive.mjs'

test('editing one card property keeps manual CSS and reset restores inheritance', () => {
  const css = 'color: #dd5522; border-color: #abcabc; color: #345678; border-radius: 0px;'
  expect(declarations(css).color).toBe('#345678')
  const updated = setDeclaration(css, 'color', '#ff3344')
  expect(declarations(updated)).toEqual({
    color: '#ff3344',
    'border-color': '#abcabc',
    'border-radius': '0px',
  })
  expect(setDeclaration(updated, 'color', null)).toBe('border-color: #abcabc; border-radius: 0px;')
  expect(declarations('border-radius: 80px; background-color: url(x);')).toEqual({
    'border-radius': '48px',
  })
  expect(setDeclaration('border-color: #fff', 'color', '#ffffff')).toContain('border-color: #fff;')
})

test('network text remains above the chart at all font scales', () => {
  for (const scale of [0.75, 1, 1.5]) {
    for (const w of [72, 128, 220, 400, 750]) {
      for (const h of [48, 90, 126, 150, 210, 300, 420]) {
        const p = network(w, h, scale)
        const bottom = p.offset + 1.45 * p.label + 1.24 * p.number
        expect(bottom).toBeLessThanOrEqual(p.boxes[0].h * (p.trend ? 0.57 : 1) + 0.001)
      }
    }
  }
})
