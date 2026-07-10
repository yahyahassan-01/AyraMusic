package me.ayra.music.ui.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties

@Composable
fun BouncyDropdownMenu(
    expanded: Boolean,
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    offset: IntOffset = IntOffset(-12, 64),
    content: @Composable ColumnScope.() -> Unit,
) {
    val visibleState = remember { MutableTransitionState(false) }

    LaunchedEffect(expanded) {
        visibleState.targetState = expanded
    }

    if (visibleState.currentState || visibleState.targetState) {
        Popup(
            alignment = Alignment.TopEnd,
            offset = offset,
            onDismissRequest = onDismissRequest,
            properties =
                PopupProperties(
                    focusable = true,
                    dismissOnBackPress = true,
                    dismissOnClickOutside = true,
                    clippingEnabled = false,
                ),
        ) {
            AnimatedVisibility(
                visibleState = visibleState,
                enter =
                    fadeIn(animationSpec = tween(90)) +
                        scaleIn(
                            initialScale = 0.86f,
                            transformOrigin = TransformOrigin(1f, 0f),
                            animationSpec =
                                spring(
                                    dampingRatio = 0.72f,
                                    stiffness = 520f,
                                ),
                        ) +
                        expandVertically(
                            expandFrom = Alignment.Top,
                            animationSpec =
                                spring(
                                    dampingRatio = 0.78f,
                                    stiffness = 480f,
                                ),
                        ),
                exit =
                    fadeOut(animationSpec = tween(90)) +
                        scaleOut(
                            targetScale = 0.94f,
                            transformOrigin = TransformOrigin(1f, 0f),
                            animationSpec = tween(120, easing = FastOutSlowInEasing),
                        ) +
                        shrinkVertically(
                            shrinkTowards = Alignment.Top,
                            animationSpec = tween(120, easing = FastOutSlowInEasing),
                        ),
            ) {
                Surface(
                    modifier =
                        modifier
                            .width(IntrinsicSize.Max)
                            .widthIn(max = 280.dp)
                            .animateContentSize(
                                animationSpec =
                                    spring(
                                        dampingRatio = 0.76f,
                                        stiffness = 430f,
                                    ),
                            ),
                    shape = RoundedCornerShape(18.dp),
                    color = MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 0.98f),
                    tonalElevation = 8.dp,
                    shadowElevation = 18.dp,
                ) {
                    Column(
                        modifier = Modifier.padding(vertical = 8.dp),
                        content = content,
                    )
                }
            }
        }
    }
}

@Composable
fun BouncyDropdownMenuItem(
    text: @Composable () -> Unit,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    leadingIcon: (@Composable () -> Unit)? = null,
    trailingIcon: (@Composable () -> Unit)? = null,
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .heightIn(min = 44.dp)
                .clickable(enabled = enabled, onClick = onClick)
                .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (leadingIcon != null) {
            Row(modifier = Modifier.size(24.dp), verticalAlignment = Alignment.CenterVertically) {
                leadingIcon()
            }
            Spacer(Modifier.size(12.dp))
        }
        Row(modifier = Modifier.weight(1f)) {
            text()
        }
        trailingIcon?.invoke()
    }
}

@Composable
fun BouncyDropdownSubmenu(
    expanded: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    AnimatedVisibility(
        visible = expanded,
        enter =
            fadeIn(animationSpec = tween(90)) +
                scaleIn(
                    initialScale = 0.96f,
                    transformOrigin = TransformOrigin(1f, 0f),
                    animationSpec =
                        spring(
                            dampingRatio = 0.74f,
                            stiffness = 560f,
                        ),
                ) +
                expandVertically(
                    expandFrom = Alignment.Top,
                    animationSpec =
                        spring(
                            dampingRatio = 0.72f,
                            stiffness = 520f,
                        ),
                ),
        exit =
            fadeOut(animationSpec = tween(80)) +
                scaleOut(
                    targetScale = 0.98f,
                    transformOrigin = TransformOrigin(1f, 0f),
                    animationSpec = tween(100, easing = FastOutSlowInEasing),
                ) +
                shrinkVertically(
                    shrinkTowards = Alignment.Top,
                    animationSpec = tween(100, easing = FastOutSlowInEasing),
                ),
    ) {
        Column(
            modifier =
                modifier.animateContentSize(
                    animationSpec =
                        spring(
                            dampingRatio = 0.74f,
                            stiffness = 500f,
                        ),
                ),
            content = content,
        )
    }
}
