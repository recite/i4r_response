accent <- "#156082"
theme_paper <- function() {
  ggplot2::theme_minimal(base_size = 11, base_family = "sans") +
    ggplot2::theme(
      panel.grid.minor = ggplot2::element_blank(),
      panel.grid.major = ggplot2::element_line(color = "grey90", linewidth = 0.3),
      strip.text = ggplot2::element_text(face = "bold", hjust = 0),
      panel.spacing = grid::unit(1, "lines"),
      axis.title = ggplot2::element_text(size = 10),
      legend.position = "bottom"
    )
}

save_figure <- function(name, plot, height = 2.6) {
  ggplot2::ggsave(
    file.path(figure_dir, name),
    plot,
    width = 6.5,
    height = height,
    dpi = 180,
    bg = "white"
  )
}
